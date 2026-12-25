import json
import logging
import math
from datetime import date, datetime
from typing import Any, Dict, List, Optional

from futu import (
    AuType,
    F10Type,
    KLType,
    NewsSubType,
    OpenQuoteContext,
    RET_OK,
)
from langchain_core.tools import tool

from ..config import settings
from .easy_tools import read_file, write_file


class DateTimeEncoder(json.JSONEncoder):
    """自定义JSON编码器，处理datetime和date对象"""

    def default(self, o):
        if isinstance(o, (datetime, date)):
            return o.isoformat()
        return super().default(o)


def _clean_value(value: Any) -> Any:
    """Convert pandas/numpy scalar values to JSON friendly Python values."""
    if value is None:
        return None
    if isinstance(value, float):
        if math.isnan(value) or math.isinf(value):
            return None
        return value
    # numpy scalars expose .item()
    if hasattr(value, "item") and not isinstance(value, (str, bytes)):
        try:
            return _clean_value(value.item())
        except Exception:
            pass
    if isinstance(value, (datetime, date)):
        return value.isoformat()
    return value


def _dataframe_to_records(df: Any) -> List[Dict[str, Any]]:
    if df is None or not hasattr(df, "to_dict"):
        return []
    try:
        if getattr(df, "empty", False):
            return []
        records = df.to_dict("records")
    except Exception:
        return []
    return [
        {str(k): _clean_value(v) for k, v in record.items()} for record in records
    ]


def _detect_market_from_code(futu_code: str) -> str:
    prefix = futu_code.split(".")[0].upper()
    if prefix in ("SH", "SZ"):
        return "A"
    if prefix == "HK":
        return "HK"
    return "US"


def normalize_futu_code(symbol: str) -> Optional[str]:
    """Normalize user supplied stock symbols into Futu code format.

    Supports:
    - Futu codes: ``US.AAPL``, ``HK.00700``, ``SH.600000``, ``SZ.000001``
    - Exchange prefixed codes: ``SH600000``, ``SZ000001``, ``HK00700``, ``USTSLA``
    - 6 digit A-share codes: ``600000`` -> ``SH.600000``, ``000001`` -> ``SZ.000001``
    - 5 digit HK codes: ``00700`` -> ``HK.00700``
    - US tickers: ``AAPL`` -> ``US.AAPL``
    """
    if not symbol or not isinstance(symbol, str):
        return None

    raw = symbol.strip().upper()
    if not raw:
        return None

    if "." in raw:
        prefix, rest = raw.split(".", 1)
        if prefix in ("US", "HK", "SH", "SZ") and rest:
            return f"{prefix}.{rest}"
        # Legacy raw symbols such as 105.AAPL or BRK.A
        if rest:
            if prefix.isdigit():
                return f"US.{rest}"
            return f"US.{raw}"

    for prefix in ("SH", "SZ", "HK"):
        if raw.startswith(prefix) and len(raw) > len(prefix):
            rest = raw[len(prefix):]
            if rest:
                return f"{prefix}.{rest}"

    if raw.startswith("US") and len(raw) > 2:
        return f"US.{raw[2:]}"

    if raw.isdigit():
        if len(raw) == 6:
            if raw.startswith(("6", "9")):
                return f"SH.{raw}"
            return f"SZ.{raw}"
        if len(raw) == 5:
            return f"HK.{raw}"

    if raw.isalpha():
        return f"US.{raw}"

    return None


def _open_quote_ctx() -> OpenQuoteContext:
    return OpenQuoteContext(
        host=settings.futu_openD_host,
        port=settings.futu_openD_port,
    )


def _parse_yyyymmdd(value: str, field_name: str) -> datetime:
    if not value:
        raise ValueError(f"{field_name}不能为空")
    try:
        return datetime.strptime(value, "%Y%m%d")
    except ValueError:
        raise ValueError(f"{field_name}格式不正确，应为 YYYYMMDD 格式")


def _determine_period(start_date: str, end_date: str) -> str:
    start_dt = _parse_yyyymmdd(start_date, "开始日期")
    end_dt = _parse_yyyymmdd(end_date, "结束日期")
    days_diff = (end_dt - start_dt).days
    if days_diff > 365:
        return "monthly"
    if days_diff > 30:
        return "weekly"
    return "daily"


def _period_to_ktype(period: str) -> str:
    mapping = {
        "daily": KLType.K_DAY,
        "weekly": KLType.K_WEEK,
        "monthly": KLType.K_MON,
    }
    if period not in mapping:
        raise ValueError(f"数据频率不正确: {period}，应为 {set(mapping.keys())}")
    return mapping[period]


def _adjust_to_autype(adjust: str) -> str:
    mapping = {
        "": AuType.NONE,
        "qfq": AuType.QFQ,
        "hfq": AuType.HFQ,
    }
    if adjust not in mapping:
        raise ValueError(f"复权类型不正确: {adjust}，应为 {set(mapping.keys())}")
    return mapping[adjust]


def _historical_units(market: str) -> Dict[str, str]:
    if market == "US":
        price_unit = "美元"
        volume_unit = "股"
        turnover_unit = "美元"
    elif market == "HK":
        price_unit = "港元"
        volume_unit = "股"
        turnover_unit = "港元"
    else:
        price_unit = "元"
        volume_unit = "手"
        turnover_unit = "元"
    return {
        "open": price_unit,
        "close": price_unit,
        "high": price_unit,
        "low": price_unit,
        "volume": volume_unit,
        "turnover": turnover_unit,
        "amplitude": "%",
        "change_percent": "%",
        "change_amount": price_unit,
        "turnover_rate": "%",
    }


def get_stock_historical_data(
    symbol: str,
    start_date: str,
    end_date: str,
    adjust: str = "",
    period: str = "auto",
) -> Dict[str, Any]:
    """Fetch historical kline data from Futu and map it to the legacy structure."""
    if not symbol:
        raise ValueError("股票代码不能为空")

    _parse_yyyymmdd(start_date, "开始日期")
    _parse_yyyymmdd(end_date, "结束日期")

    valid_adjusts = {"", "qfq", "hfq"}
    if adjust not in valid_adjusts:
        raise ValueError(f"复权类型不正确: {adjust}，应为 {valid_adjusts}")

    valid_periods = {"auto", "daily", "weekly", "monthly"}
    if period not in valid_periods:
        raise ValueError(f"数据频率不正确: {period}，应为 {valid_periods}")

    futu_code = normalize_futu_code(symbol)
    if not futu_code:
        raise ValueError(f"无法识别股票代码 {symbol} 的市场类型")

    market = _detect_market_from_code(futu_code)
    if period == "auto":
        period = _determine_period(start_date, end_date)

    ktype = _period_to_ktype(period)
    autype = _adjust_to_autype(adjust)
    start = _parse_yyyymmdd(start_date, "开始日期").strftime("%Y-%m-%d")
    end = _parse_yyyymmdd(end_date, "结束日期").strftime("%Y-%m-%d")

    quote_ctx = _open_quote_ctx()
    try:
        ret, data, _ = quote_ctx.request_history_kline(
            code=futu_code,
            start=start,
            end=end,
            ktype=ktype,
            autype=autype,
            max_count=None,
        )
        if ret != RET_OK:
            return {
                "error": f"获取股票 {symbol} 历史行情数据失败: {data}",
                "symbol": symbol,
                "start_date": start_date,
                "end_date": end_date,
            }

        records = _dataframe_to_records(data)
        formatted_records: List[Dict[str, Any]] = []
        for record in records:
            last_close = record.get("last_close")
            close = record.get("close")
            high = record.get("high")
            low = record.get("low")

            change_amount = None
            if isinstance(close, (int, float)) and isinstance(last_close, (int, float)):
                change_amount = close - last_close

            change_percent = record.get("change_rate")
            if (
                change_percent is None
                and isinstance(close, (int, float))
                and isinstance(last_close, (int, float))
                and last_close
            ):
                change_percent = (close - last_close) / last_close * 100

            amplitude = None
            if (
                isinstance(high, (int, float))
                and isinstance(low, (int, float))
                and isinstance(last_close, (int, float))
                and last_close
            ):
                amplitude = (high - low) / last_close * 100

            formatted_records.append(
                {
                    "date": record.get("time_key"),
                    "symbol": symbol,
                    "open": record.get("open"),
                    "close": close,
                    "high": high,
                    "low": low,
                    "volume": record.get("volume"),
                    "turnover": record.get("turnover"),
                    "amplitude": amplitude,
                    "change_percent": change_percent,
                    "change_amount": change_amount,
                    "turnover_rate": record.get("turnover_rate"),
                }
            )

        return {
            "symbol": symbol,
            "market": market,
            "period": period,
            "adjust": adjust,
            "total_records": len(formatted_records),
            "data": formatted_records,
            "units": _historical_units(market),
        }
    finally:
        quote_ctx.close()


def get_stock_value(symbol: str) -> Dict[str, Any]:
    """Futu does not expose historical valuation series yet; return empty structure."""
    if not symbol:
        raise ValueError("股票代码不能为空")

    return {
        "symbol": symbol,
        "date": None,
        "close_price": None,
        "change_percent": None,
        "total_market_cap": None,
        "circulating_market_cap": None,
        "total_shares": None,
        "circulating_shares": None,
        "pe_ttm": None,
        "pe_static": None,
        "pb_ratio": None,
        "peg_ratio": None,
        "pcf_ratio": None,
        "ps_ratio": None,
        "data": [],
        "total_records": 0,
        "units": {
            "close_price": "元",
            "change_percent": "%",
            "total_market_cap": "元",
            "circulating_market_cap": "元",
            "total_shares": "股",
            "circulating_shares": "股",
            "pe_ttm": "倍",
            "pe_static": "倍",
            "pb_ratio": "倍",
            "peg_ratio": "倍",
            "pcf_ratio": "倍",
            "ps_ratio": "倍",
        },
        "message": "futu-api 暂不支持历史估值序列数据",
    }


_STATEMENT_TYPE_MAP = {
    "利润表": 1,
    "综合损益表": 1,
    "资产负债表": 2,
    "现金流量表": 3,
    "关键指标": 4,
}

_PERIOD_KEYWORDS = {
    "按报告期",
    "按年度",
    "按单季度",
    "年报",
    "年度",
    "单季报",
    "累计季报",
    "报告期",
}


def _map_financial_type(indicator: str) -> Optional[str]:
    mapping = {
        "年报": F10Type.ANNUAL,
        "年度": F10Type.ANNUAL,
        "按年度": F10Type.ANNUAL,
        "ANNUAL": F10Type.ANNUAL,
        "单季报": F10Type.QUARTERLY,
        "按单季度": F10Type.QUARTERLY,
        "QUARTERLY": F10Type.QUARTERLY,
        "累计季报": F10Type.MUL_QUARTERLY,
        "按报告期": F10Type.MUL_QUARTERLY,
        "报告期": F10Type.MUL_QUARTERLY,
        "MUL_QUARTERLY": F10Type.MUL_QUARTERLY,
    }
    return mapping.get(indicator)


def _map_a_share_indicator(indicator: str, symbol: str = "") -> str:
    if indicator in {"按报告期", "按年度", "按单季度"}:
        return indicator
    if indicator == "年报":
        return "按年度"
    if indicator == "单季报":
        return "按单季度"
    if indicator == "累计季报":
        return "按报告期"
    if symbol in {"按报告期", "按年度", "按单季度"}:
        return symbol
    return "按报告期"


def _format_statement_reports(result: Any) -> List[Dict[str, Any]]:
    if not isinstance(result, dict):
        return []
    reports = result.get("report_list")
    if not isinstance(reports, list):
        return []
    return reports


def _format_futu_statement_result(
    stock: str,
    symbol: str,
    indicator: str,
    result: Any,
) -> Dict[str, Any]:
    reports = _format_statement_reports(result)
    grouped_data: Dict[str, List[Dict[str, Any]]] = {}
    total_records = 0
    security_name = None
    currency_code = None

    for report in reports:
        report_date = report.get("date_time_str") or str(report.get("date_time") or "")
        if not report_date:
            report_date = str(report.get("fiscal_year") or "unknown")
        currency_code = currency_code or report.get("currency_code")
        items = report.get("item_list") or []
        formatted_items: List[Dict[str, Any]] = []
        for item in items:
            field_id = item.get("field_id")
            display_name = item.get("display_name") or (
                str(field_id) if field_id is not None else ""
            )
            formatted_items.append(
                {
                    "item_name": display_name,
                    "amount": _clean_value(item.get("data")),
                    "std_item_code": field_id,
                    "report_type": report.get("financial_type"),
                    "yoy": _clean_value(item.get("yoy")),
                    "qoq": _clean_value(item.get("qoq")),
                }
            )
        if formatted_items:
            grouped_data.setdefault(report_date, []).extend(formatted_items)
            total_records += len(formatted_items)

    return {
        "stock": stock,
        "symbol": symbol,
        "indicator": indicator,
        "security_code": None,
        "security_name": security_name,
        "currency_code": currency_code,
        "report_data": grouped_data,
        "total_records": total_records,
        "report_dates": list(grouped_data.keys()),
    }


def _format_a_share_statement_section(
    result: Any,
    error: Optional[str] = None,
) -> Dict[str, Any]:
    if error:
        return {
            "error": error,
            "records": [],
            "total_records": 0,
            "columns": [],
        }

    records: List[Dict[str, Any]] = []
    for report in _format_statement_reports(result):
        report_date = report.get("date_time_str") or str(report.get("date_time") or "")
        for item in report.get("item_list") or []:
            field_id = item.get("field_id")
            display_name = item.get("display_name") or (
                str(field_id) if field_id is not None else ""
            )
            records.append(
                {
                    "report_date": report_date,
                    "fiscal_year": report.get("fiscal_year"),
                    "financial_type": report.get("financial_type"),
                    "period_text": report.get("period_text"),
                    "currency_code": report.get("currency_code"),
                    "item_name": display_name,
                    "amount": _clean_value(item.get("data")),
                    "std_item_code": field_id,
                    "report_type": report.get("financial_type"),
                    "yoy": _clean_value(item.get("yoy")),
                    "qoq": _clean_value(item.get("qoq")),
                }
            )
    columns = [
        "report_date",
        "fiscal_year",
        "financial_type",
        "period_text",
        "currency_code",
        "item_name",
        "amount",
        "std_item_code",
        "report_type",
        "yoy",
        "qoq",
    ]
    return {
        "records": records,
        "total_records": len(records),
        "columns": columns,
    }


def _fetch_statement(
    quote_ctx: OpenQuoteContext,
    futu_code: str,
    statement_type: int,
    financial_type: Optional[str],
    num: int = 10,
):
    kwargs: Dict[str, Any] = {
        "code": futu_code,
        "statement_type": statement_type,
        "num": num,
    }
    if financial_type is not None:
        kwargs["financial_type"] = financial_type
    return quote_ctx.get_financials_statements(**kwargs)


def _fetch_revenue_breakdown(
    quote_ctx: OpenQuoteContext, futu_code: str
) -> Optional[Dict[str, Any]]:
    try:
        ret, data = quote_ctx.get_financials_revenue_breakdown(futu_code)
        if ret != RET_OK:
            return None
        return _sanitize_any(data)
    except Exception as e:
        logging.warning(f"Failed to get revenue breakdown for {futu_code}: {e}")
        return None


def _sanitize_any(value: Any) -> Any:
    if isinstance(value, dict):
        return {str(k): _sanitize_any(v) for k, v in value.items()}
    if isinstance(value, (list, tuple)):
        return [_sanitize_any(v) for v in value]
    return _clean_value(value)


def get_stock_financial_report(
    stock: str,
    symbol: str = "资产负债表",
    indicator: str = "单季报",
) -> Dict[str, Any]:
    """Fetch financial statements from Futu and map to legacy structure."""
    if not stock:
        raise ValueError("股票代码不能为空")

    futu_code = normalize_futu_code(stock)
    if not futu_code:
        return {
            "error": f"无法识别的股票代码格式: {stock}",
            "stock": stock,
            "symbol": symbol,
            "indicator": indicator,
        }

    is_a_share = futu_code.startswith(("SH.", "SZ."))

    quote_ctx = _open_quote_ctx()
    try:
        if is_a_share:
            a_indicator = _map_a_share_indicator(indicator, symbol)
            financial_type = _map_financial_type(a_indicator)
            sections = {}
            statement_map = {
                "balance_sheet": 2,
                "income_statement": 1,
                "cash_flow": 3,
            }
            for key, statement_type in statement_map.items():
                ret, data = _fetch_statement(
                    quote_ctx, futu_code, statement_type, financial_type
                )
                if ret != RET_OK:
                    sections[key] = _format_a_share_statement_section(
                        None, error=f"Futu API error: {data}"
                    )
                else:
                    sections[key] = _format_a_share_statement_section(data)

            result: Dict[str, Any] = {
                "symbol": stock,
                "indicator": a_indicator,
                "balance_sheet": sections["balance_sheet"],
                "income_statement": sections["income_statement"],
                "cash_flow": sections["cash_flow"],
            }
            breakdown = _fetch_revenue_breakdown(quote_ctx, futu_code)
            if breakdown is not None:
                result["revenue_breakdown"] = breakdown
            return result

        statement_type = _STATEMENT_TYPE_MAP.get(symbol, 2)
        financial_type = _map_financial_type(indicator)
        ret, data = _fetch_statement(
            quote_ctx, futu_code, statement_type, financial_type
        )
        if ret != RET_OK:
            return {
                "error": f"获取股票 {stock} 财务报表数据失败: {data}",
                "stock": stock,
                "symbol": symbol,
                "indicator": indicator,
            }

        result = _format_futu_statement_result(stock, symbol, indicator, data)
        breakdown = _fetch_revenue_breakdown(quote_ctx, futu_code)
        if breakdown is not None:
            result["revenue_breakdown"] = breakdown
        return result
    finally:
        quote_ctx.close()


def _map_snapshot_to_spot_data(
    record: Dict[str, Any],
    symbol: str,
    futu_code: str,
) -> Dict[str, Any]:
    market = futu_code.split(".")[0].upper()
    currency = {"HK": "港元", "US": "美元", "SH": "元", "SZ": "元"}.get(
        market, "元"
    )

    last_price = record.get("last_price")
    prev_close = record.get("prev_close_price")
    change_amount = None
    change_percent = None
    if isinstance(last_price, (int, float)) and isinstance(prev_close, (int, float)):
        change_amount = last_price - prev_close
        if prev_close:
            change_percent = (last_price - prev_close) / prev_close * 100

    amplitude = None
    high = record.get("high_price")
    low = record.get("low_price")
    if (
        isinstance(high, (int, float))
        and isinstance(low, (int, float))
        and isinstance(prev_close, (int, float))
        and prev_close
    ):
        amplitude = (high - low) / prev_close * 100

    result: Dict[str, Any] = {
        "symbol": symbol,
        "name": record.get("name"),
        "exchange": market,
        "currency": currency,
        "current_price": last_price,
        "open": record.get("open_price"),
        "high": high,
        "low": low,
        "previous_close": prev_close,
        "change_amount": change_amount,
        "change_percent": change_percent,
        "amplitude": amplitude,
        "volume": record.get("volume"),
        "turnover": record.get("turnover"),
        "turnover_rate": record.get("turnover_rate"),
        "pe_ttm": record.get("pe_ttm_ratio"),
        "pe_static": record.get("pe_ratio"),
        "pe_dynamic": record.get("pe_ratio"),
        "pb_ratio": record.get("pb_ratio"),
        "eps": record.get("earning_per_share"),
        "nav_per_share": record.get("net_asset_per_share"),
        "total_shares": record.get("issued_shares"),
        "circulating_shares": record.get("outstanding_shares"),
        "circulating_market_cap": record.get("circular_market_val"),
        "market_cap": record.get("total_market_val"),
        "dividend_ttm": record.get("dividend_ttm"),
        "dividend_yield_ttm": record.get("dividend_ratio_ttm"),
        "timestamp": record.get("update_time"),
        "week_52_high": None,
        "week_52_low": None,
        "limit_up": None,
        "limit_down": None,
        "min_trade_unit": None,
        "goodwill_in_net_assets": None,
        "average_price": None,
        "ytd_change_percent": None,
        "issue_date": None,
        "nav_to_market_cap": None,
        "units": {
            "week_52_high": currency,
            "circulating_shares": "股",
            "limit_down": currency,
            "high": currency,
            "circulating_market_cap": currency,
            "min_trade_unit": "股",
            "change_amount": currency,
            "eps": currency,
            "previous_close": currency,
            "volume": "股",
            "turnover_rate": "%",
            "week_52_low": currency,
            "pe_dynamic": "倍",
            "total_shares": "股",
            "goodwill_in_net_assets": currency,
            "average_price": currency,
            "change_percent": "%",
            "amplitude": "%",
            "current_price": currency,
            "ytd_change_percent": "%",
            "low": currency,
            "nav_to_market_cap": "倍",
            "dividend_ttm": currency,
            "dividend_yield_ttm": "%",
            "nav_per_share": currency,
            "pe_static": "倍",
            "turnover": currency,
            "pb_ratio": "倍",
            "limit_up": currency,
            "pe_ttm": "倍",
            "open": currency,
        },
    }
    return result


def get_stock_spot_data(symbol: str) -> Dict[str, Any]:
    """Fetch latest market snapshot from Futu and map to legacy spot structure."""
    if not symbol:
        raise ValueError("股票代码不能为空")

    futu_code = normalize_futu_code(symbol)
    if not futu_code:
        return {"error": f"无法识别股票代码: {symbol}", "symbol": symbol}

    quote_ctx = _open_quote_ctx()
    try:
        ret, data = quote_ctx.get_market_snapshot([futu_code])
        if ret != RET_OK:
            return {
                "error": f"获取股票 {symbol} 行情数据失败: {data}",
                "symbol": symbol,
            }
        records = _dataframe_to_records(data)
        if not records:
            return {
                "error": f"未找到股票 {symbol} 的行情数据",
                "symbol": symbol,
            }
        return _map_snapshot_to_spot_data(records[0], symbol, futu_code)
    finally:
        quote_ctx.close()


def get_stock_peer_comparison(symbol: str) -> Dict[str, Any]:
    """Futu has no peer comparison data; return an empty structure."""
    if not symbol:
        raise ValueError("股票代码不能为空")

    futu_code = normalize_futu_code(symbol)
    market = "A股"
    if futu_code:
        detected = _detect_market_from_code(futu_code)
        market = {"A": "A股", "HK": "港股", "US": "美股"}.get(detected, "A股")

    def _empty_section() -> Dict[str, Any]:
        return {"symbol": symbol, "comparison_data": [], "units": {}}

    return {
        "symbol": symbol,
        "market": market,
        "growth_comparison": _empty_section(),
        "valuation_comparison": _empty_section(),
        "dupont_comparison": _empty_section(),
        "scale_comparison": _empty_section(),
        "units": {
            "growth_comparison": {},
            "valuation_comparison": {},
            "dupont_comparison": {},
            "scale_comparison": {},
        },
        "message": "futu-api 暂不支持同行比较数据",
    }


def _news_keyword(symbol: str, futu_code: Optional[str]) -> str:
    if futu_code and "." in futu_code:
        return futu_code.split(".", 1)[1]
    return symbol.strip()


def get_stock_news(symbol: str, max_count: int = 10) -> Dict[str, Any]:
    """Fetch stock related news from Futu search news API."""
    if not symbol:
        raise ValueError("股票代码不能为空")

    futu_code = normalize_futu_code(symbol)
    keyword = _news_keyword(symbol, futu_code)

    quote_ctx = _open_quote_ctx()
    try:
        ret, data = quote_ctx.get_search_news(
            keyword=keyword,
            max_count=max_count,
            news_sub_type=NewsSubType.ALL,
        )
        if ret != RET_OK:
            return {
                "error": f"获取股票 {symbol} 新闻资讯数据失败: {data}",
                "symbol": symbol,
                "news": [],
                "total_count": 0,
            }

        records = _dataframe_to_records(data)
        news_list: List[Dict[str, Any]] = []
        for record in records:
            related = record.get("related_securities")
            if isinstance(related, (list, tuple)):
                keywords = ",".join(str(x) for x in related)
            elif related is not None:
                keywords = str(related)
            else:
                keywords = symbol
            news_list.append(
                {
                    "keywords": keywords,
                    "title": record.get("title") or "",
                    "content": record.get("content") or "",
                    "publish_time": record.get("publish_time") or "",
                    "source": record.get("source") or "",
                    "url": record.get("url") or "",
                    "news_sub_type": record.get("news_sub_type"),
                    "view_count": record.get("view_count"),
                }
            )

        return {
            "symbol": symbol,
            "news": news_list,
            "total_count": len(news_list),
        }
    finally:
        quote_ctx.close()


def _cached_tool_call(
    tool_name: str,
    cache_key: str,
    loader,
    error_payload: Dict[str, Any],
) -> Dict[str, Any]:
    try:
        cached_data = read_file(tool_name, cache_key)
        if cached_data:
            logging.info(f"从缓存读取 {tool_name} {cache_key}")
            return json.loads(cached_data)
    except Exception as e:
        logging.warning(f"读取缓存失败 {tool_name} {cache_key}: {e}")

    try:
        result = loader()
    except Exception as e:
        error_msg = f"{tool_name} 调用失败: {e}"
        logging.error(error_msg)
        payload = dict(error_payload)
        payload["error"] = error_msg
        return payload

    if isinstance(result, dict) and "error" not in result:
        try:
            write_file(
                tool_name,
                cache_key,
                json.dumps(result, ensure_ascii=False, cls=DateTimeEncoder),
            )
        except Exception as e:
            logging.warning(f"写入缓存失败 {tool_name} {cache_key}: {e}")

    return result


@tool
def QueryStockHistoricalData(
    symbol: str, start_date: str, end_date: str, adjust: str = "", period: str = "auto"
) -> Dict[str, Any]:
    """
    获取股票历史行情数据（Futu OpenD）。

    根据时间跨度自动选择数据频率：
    - 默认获取daily数据
    - 时间跨度大于一个月的获取weekly数据
    - 时间跨度大于一年的获取monthly数据

    Args:
        symbol: 股票代码，例如 "000001"、"00700"、"AAPL"、"SH.600000"
        start_date: 开始日期，格式为 "YYYYMMDD"，如 "20230101"
        end_date: 结束日期，格式为 "YYYYMMDD"，如 "20231231"
        adjust: 复权类型，可选值: {"", "qfq", "hfq"}，默认为 "" (不复权)
        period: 数据频率，可选值: {"auto", "daily", "weekly", "monthly"}，默认为 "auto"

    Returns:
        Dict[str, Any]: 包含历史行情数据的字典，如果查询失败则返回错误信息
    """
    cache_key = f"{symbol}_{start_date}_{end_date}_{adjust}_{period}"
    return _cached_tool_call(
        "QueryStockHistoricalData",
        cache_key,
        lambda: get_stock_historical_data(symbol, start_date, end_date, adjust, period),
        {
            "error": f"获取股票 {symbol} 历史行情数据失败",
            "symbol": symbol,
            "start_date": start_date,
            "end_date": end_date,
        },
    )


@tool
def QueryStockValue(symbol: str) -> Dict[str, Any]:
    """
    执行个股估值查询。Futu 暂不支持历史估值序列，当前返回空结构。

    Args:
        symbol: 股票代码，例如 "002044" 或 "300766"

    Returns:
        Dict[str, Any]: 空估值结构
    """
    cache_key = f"{symbol}"
    return _cached_tool_call(
        "QueryStockValue",
        cache_key,
        lambda: get_stock_value(symbol),
        {"symbol": symbol, "data": [], "total_records": 0},
    )


@tool
def QueryStockFinacialReport(
    stock: str, symbol: str = "资产负债表", indicator: str = "单季报"
) -> Dict[str, Any]:
    """
    查询股票财务报表数据（Futu OpenD）。

    Args:
        stock: 股票代码
            - A股: 6位数字代码，如 "000001"
            - 港股: 5位数字代码，如 "00700"
            - 美股: 字母代码，如 "AAPL"
        symbol: 报表类型
            - 可选值: {"资产负债表", "利润表", "综合损益表", "现金流量表"}
        indicator: 报告期类型
            - 可选值: {"年报", "单季报", "累计季报", "年度", "报告期"}

    Returns:
        Dict[str, Any]: 包含财务报表数据的字典，如果查询失败则返回错误信息
    """
    if not stock:
        return {
            "error": "股票代码不能为空",
            "stock": stock,
            "symbol": symbol,
            "indicator": indicator,
        }

    cache_key = f"{stock}_{symbol}_{indicator}"
    return _cached_tool_call(
        "QueryStockFinacialReport",
        cache_key,
        lambda: get_stock_financial_report(stock, symbol, indicator),
        {"error": f"查询股票 {stock} 财务报表数据失败", "stock": stock},
    )


@tool
def QueryStockSpotData(symbol: str) -> Dict[str, Any]:
    """
    获取指定股票最新的行情数据（Futu OpenD）。

    Args:
        symbol: 证券代码，例如 "SH600000", "SZ000001", "USTSLA", "HK00700"

    Returns:
        Dict[str, Any]: 包含最新行情数据的字典，如果查询失败则返回错误信息
    """
    cache_key = f"{symbol}"
    return _cached_tool_call(
        "QueryStockSpotData",
        cache_key,
        lambda: get_stock_spot_data(symbol),
        {"error": f"获取股票 {symbol} 行情数据失败", "symbol": symbol},
    )


@tool
def QueryStockPeerComparison(symbol: str) -> Dict[str, Any]:
    """
    获取股票同行比较数据。Futu 暂不支持同行比较，当前返回空结构。

    Args:
        symbol: 股票代码，例如 "000001"、"00700"、"AAPL"

    Returns:
        Dict[str, Any]: 包含空同行比较数据的字典
    """
    cache_key = f"{symbol}"
    return _cached_tool_call(
        "QueryStockPeerComparison",
        cache_key,
        lambda: get_stock_peer_comparison(symbol),
        {"error": f"查询股票 {symbol} 同行比较数据失败", "symbol": symbol},
    )


@tool
def QueryStockNews(symbol: str) -> Dict[str, Any]:
    """
    获取指定股票的最新新闻资讯数据（Futu OpenD）。

    Args:
        symbol: 股票代码，例如 "603777"、"00700"、"AAPL"

    Returns:
        Dict[str, Any]: 包含新闻数据的字典，如果查询失败则返回错误信息
    """
    cache_key = f"{symbol}"
    return _cached_tool_call(
        "QueryStockNews",
        cache_key,
        lambda: get_stock_news(symbol),
        {"error": f"获取股票 {symbol} 新闻资讯数据失败", "symbol": symbol, "news": [], "total_count": 0},
    )
