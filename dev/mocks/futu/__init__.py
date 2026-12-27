"""Local stub of the `futu` package for the invest-easy local dev environment.

Placed first on PYTHONPATH so `import futu` resolves here instead of the real
futu-api package (which requires a running FutuOpenD on 127.0.0.1:1000).
Returns deterministic in-process mock DataFrames / dicts matching the subset of
futu-api 10.14 used by the app (including futu_tools.py report tools).
"""
from __future__ import annotations

import hashlib
from datetime import datetime, timedelta

import pandas as pd

RET_OK = 0
RET_ERROR = -1


class Market:
    HK = "HK"
    US = "US"
    SH = "SH"
    SZ = "SZ"


class SecurityType:
    STOCK = "STOCK"
    ETF = "ETF"
    IDX = "IDX"


class SubType:
    RT_DATA = "RT_DATA"


class AuType:
    NONE = "None"
    QFQ = "qfq"
    HFQ = "hfq"


class F10Type:
    NONE = "None"
    ANNUAL = "ANNUAL"
    QUARTERLY = "QUARTERLY"
    MUL_QUARTERLY = "MUL_QUARTERLY"
    QUARTERLY_ANNUAL = "QUARTERLY_ANNUAL"
    Q1 = "Q1"
    Q2 = "Q2"
    Q3 = "Q3"
    Q4 = "Q4"
    Q6 = "Q6"
    Q9 = "Q9"


class KLType:
    NONE = "N/A"
    K_1M = "K_1M"
    K_3M = "K_3M"
    K_5M = "K_5M"
    K_10M = "K_10M"
    K_15M = "K_15M"
    K_30M = "K_30M"
    K_60M = "K_60M"
    K_120M = "K_120M"
    K_180M = "K_180M"
    K_240M = "K_240M"
    K_DAY = "K_DAY"
    K_WEEK = "K_WEEK"
    K_MON = "K_MON"
    K_QUARTER = "K_QUARTER"
    K_YEAR = "K_YEAR"


class NewsSubType:
    ALL = "ALL"
    NEWS = "NEWS"
    NOTICE = "NOTICE"
    RATING = "RATING"


class SysConfig:
    @staticmethod
    def enable_proto_encrypt(is_encrypt=True):
        return None

    @staticmethod
    def set_init_rsa_file(path):
        return None


_MARKET_NAMES = {
    "HK.00700": "Tencent Holdings",
    "HK.00005": "HSBC Holdings",
    "HK.09988": "Alibaba-SW",
    "HK.02800": "Tracker Fund of Hong Kong",
    "HK.800000": "Hang Seng Index",
    "HK.03032": "CSOP Hang Seng TECH Index ETF",
    "US.QQQ": "Invesco QQQ Trust",
    "US.AAPL": "Apple Inc.",
    "US.MSFT": "Microsoft Corp.",
    "US.TSLA": "Tesla Inc.",
    "SH.000001": "SSE Composite Index",
    "SH.000300": "CSI 300 Index",
    "SH.600519": "Kweichow Moutai",
    "SZ.399001": "SZSE Component Index",
    "SZ.399006": "ChiNext Index",
    "SZ.000001": "Ping An Bank",
}

_MARKET_UNIVERSE = {
    "HK": {
        "STOCK": ["HK.00700", "HK.00005", "HK.09988"],
        "ETF": ["HK.02800", "HK.03032"],
        "IDX": ["HK.800000"],
    },
    "US": {
        "STOCK": ["US.AAPL", "US.MSFT", "US.TSLA"],
        "ETF": ["US.QQQ"],
        "IDX": [],
    },
    "SH": {
        "STOCK": ["SH.600519"],
        "ETF": [],
        "IDX": ["SH.000001", "SH.000300"],
    },
    "SZ": {
        "STOCK": ["SZ.000001"],
        "ETF": [],
        "IDX": ["SZ.399001", "SZ.399006"],
    },
}


def _name_for(code: str) -> str:
    return _MARKET_NAMES.get(code, f"Mock {code}")


def _seed(code: str) -> int:
    return int(hashlib.md5(code.encode("utf-8")).hexdigest()[:8], 16)


def _base_price(code: str) -> float:
    return round(20.0 + (_seed(code) % 18000) / 100.0, 2)


def _currency_for(code: str) -> str:
    market = code.split(".")[0].upper()
    return {"HK": "HKD", "US": "USD", "SH": "CNY", "SZ": "CNY"}.get(market, "USD")


class OpenQuoteContext:
    """In-process stub matching the subset of Futu OpenQuoteContext used by the app."""

    def __init__(self, host="127.0.0.1", port=1000, is_encrypt=False, **kwargs):
        self.host = host
        self.port = port

    def __enter__(self):
        return self

    def __exit__(self, exc_type, exc, tb):
        self.close()
        return False

    def close(self):
        return None

    def get_market_snapshot(self, code_list):
        if not code_list:
            return RET_OK, pd.DataFrame()
        rows = []
        for code in code_list:
            price = _base_price(code)
            seed = _seed(code)
            prev_close = round(price * (1 - ((seed % 300) - 150) / 10000.0), 2)
            change = round(price - prev_close, 2)
            change_rate = round((change / prev_close) * 100.0, 2) if prev_close else 0.0
            high = round(max(price, prev_close) * 1.01, 2)
            low = round(min(price, prev_close) * 0.99, 2)
            open_price = round(prev_close * 1.002, 2)
            volume = 1_000_000 + seed % 9_000_000
            turnover = round(volume * price, 2)
            rows.append(
                {
                    "code": code,
                    "name": _name_for(code),
                    "update_time": datetime.now().strftime("%Y-%m-%d %H:%M:%S"),
                    "last_price": price,
                    "open_price": open_price,
                    "high_price": high,
                    "low_price": low,
                    "prev_close_price": prev_close,
                    "volume": volume,
                    "turnover": turnover,
                    "turnover_rate": round(0.5 + (seed % 500) / 100.0, 2),
                    "suspension": False,
                    "listing_date": "2010-01-01",
                    "lot_size": 100,
                    "price_spread": 0.01,
                    "amplitude": round((high - low) / prev_close * 100.0, 2),
                    "avg_price": round((high + low) / 2, 2),
                    "bid_price": round(price - 0.01, 2),
                    "ask_price": round(price + 0.01, 2),
                    "bid_vol": 1000,
                    "ask_vol": 1000,
                    "pe_ratio": round(8.0 + (seed % 3000) / 100.0, 2),
                    "pb_ratio": round(0.8 + (seed % 500) / 100.0, 2),
                    "pe_ttm_ratio": round(8.0 + (seed % 3000) / 100.0, 2),
                    "total_market_val": round(turnover * 50, 2),
                    "circular_market_val": round(turnover * 40, 2),
                    "earning_per_share": round(price / 15.0, 2),
                    "net_asset_per_share": round(price / 2.5, 2),
                    "dividend_ttm": round(price * 0.02, 2),
                    "dividend_ratio_ttm": 2.0,
                    "sec_status": "NORMAL",
                    "equity_valid": True,
                    "issued_shares": 1_000_000_000,
                    "outstanding_shares": 800_000_000,
                    "change_rate": change_rate,
                    "change_value": change,
                }
            )
        return RET_OK, pd.DataFrame(rows)

    def subscribe(self, code_list, sub_types, is_first_push=False, subscribe_push=False):
        return RET_OK, None

    def unsubscribe(self, code_list, sub_types):
        return RET_OK, None

    def get_rt_data(self, code):
        price = _base_price(code)
        seed = _seed(code)
        last_close = round(price * 0.99, 2)
        base_time = datetime.now().replace(hour=9, minute=30, second=0, microsecond=0)
        rows = []
        for i in range(6):
            ts = base_time + timedelta(minutes=5 * i)
            cur = round(price + ((seed + i * 7) % 100 - 50) / 100.0, 2)
            rows.append(
                {
                    "code": code,
                    "name": _name_for(code),
                    "time": ts.strftime("%Y-%m-%d %H:%M:%S"),
                    "is_blank": False,
                    "opened_mins": 5 * i,
                    "cur_price": cur,
                    "last_close": last_close,
                    "avg_price": round((cur + last_close) / 2, 2),
                    "volume": 10000 * (i + 1),
                    "turnover": round(10000 * (i + 1) * cur, 2),
                }
            )
        return RET_OK, pd.DataFrame(rows)

    def get_stock_basicinfo(self, market, stock_type=None, **kwargs):
        market = str(market)
        stock_type = str(stock_type) if stock_type is not None else "STOCK"
        codes = list(_MARKET_UNIVERSE.get(market, {}).get(stock_type, []))
        columns = [
            "code", "name", "lot_size", "stock_type", "stock_child_type",
            "stock_owner", "option_type", "strike_time", "strike_price",
            "suspension", "listing_date", "stock_id", "delisting",
            "index_option_type", "main_contract", "last_trade_time",
            "exchange_type",
        ]
        rows = []
        for idx, code in enumerate(codes):
            rows.append(
                {
                    "code": code,
                    "name": _name_for(code),
                    "lot_size": 100,
                    "stock_type": stock_type,
                    "stock_child_type": "",
                    "stock_owner": "",
                    "option_type": "",
                    "strike_time": None,
                    "strike_price": None,
                    "suspension": False,
                    "listing_date": "2010-01-01",
                    "stock_id": _seed(code) % 100000 + idx,
                    "delisting": False,
                    "index_option_type": "",
                    "main_contract": False,
                    "last_trade_time": "2026-12-25",
                    "exchange_type": market,
                }
            )
        return RET_OK, pd.DataFrame(rows, columns=columns)

    def request_history_kline(
        self,
        code,
        start=None,
        end=None,
        ktype=KLType.K_DAY,
        autype=AuType.QFQ,
        fields=None,
        max_count=1000,
        page_req_key=None,
        extended_time=False,
        session=None,
        **kwargs,
    ):
        columns = [
            "code", "time_key", "open", "close", "high", "low", "pe_ratio",
            "turnover_rate", "volume", "turnover", "change_rate", "last_close",
        ]
        try:
            end_dt = datetime.strptime(end, "%Y-%m-%d") if end else datetime.now()
            start_dt = (
                datetime.strptime(start, "%Y-%m-%d")
                if start
                else end_dt - timedelta(days=365)
            )
        except ValueError:
            return RET_ERROR, "invalid start/end date format", None
        if start_dt > end_dt:
            return RET_OK, pd.DataFrame(columns=columns), None

        step_days = 1
        if ktype == KLType.K_WEEK:
            step_days = 7
        elif ktype in (KLType.K_MON, KLType.K_QUARTER):
            step_days = 30
        elif ktype == KLType.K_YEAR:
            step_days = 365

        # Generate at most 30 deterministic bars ending at end_dt.
        count = min(30, max(1, (end_dt - start_dt).days // step_days + 1))
        if isinstance(max_count, int) and max_count > 0:
            count = min(count, max_count)
        seed = _seed(code)
        base = _base_price(code)
        rows = []
        for i in range(count):
            ts = end_dt - timedelta(days=step_days * (count - 1 - i))
            drift = ((seed + i * 13) % 200 - 100) / 1000.0
            close = round(base * (1 + drift), 2)
            open_price = round(close * (1 - ((seed + i) % 20 - 10) / 1000.0), 2)
            high = round(max(open_price, close) * 1.01, 2)
            low = round(min(open_price, close) * 0.99, 2)
            prev_close = round(close / (1 + drift if drift else 1.0), 2)
            if i > 0:
                prev_close = rows[-1]["close"]
            change_rate = (
                round((close - prev_close) / prev_close * 100.0, 2)
                if prev_close
                else 0.0
            )
            volume = 100_000 + (seed + i * 977) % 900_000
            rows.append(
                {
                    "code": code,
                    "time_key": ts.strftime("%Y-%m-%d 00:00:00"),
                    "open": open_price,
                    "close": close,
                    "high": high,
                    "low": low,
                    "pe_ratio": round(10.0 + (seed % 2500) / 100.0, 2),
                    "turnover_rate": round(0.5 + (seed + i) % 300 / 100.0, 2),
                    "volume": volume,
                    "turnover": round(volume * close, 2),
                    "change_rate": change_rate,
                    "last_close": prev_close,
                }
            )
        return RET_OK, pd.DataFrame(rows, columns=columns), None

    def get_financials_statements(
        self,
        code,
        statement_type=None,
        financial_type=None,
        currency_code=None,
        next_key=None,
        num=None,
        **kwargs,
    ):
        if not code:
            return RET_ERROR, "code is required"
        currency = currency_code or _currency_for(code)
        ftype = str(financial_type) if financial_type else F10Type.ANNUAL
        seed = _seed(code)
        statement_names = {
            1: [("Revenue", 100.0), ("Gross Profit", 55.0), ("Operating Income", 30.0), ("Net Income", 22.0)],
            2: [("Total Assets", 500.0), ("Total Liabilities", 220.0), ("Total Equity", 280.0), ("Cash & Equivalents", 90.0)],
            3: [("Operating Cash Flow", 35.0), ("Investing Cash Flow", -12.0), ("Financing Cash Flow", -8.0), ("Net Cash Change", 15.0)],
            4: [("EPS", 2.5), ("ROE", 12.5), ("Gross Margin", 55.0), ("Debt Ratio", 44.0)],
        }
        items_def = statement_names.get(int(statement_type or 2), statement_names[2])
        structure_list = [
            {"field_id": idx + 1, "display_name": name}
            for idx, (name, _) in enumerate(items_def)
        ]
        if "QUARTER" in ftype or ftype in ("Q1", "Q2", "Q3", "Q4"):
            report_date = "2024-09-30"
            fiscal_year = 2024
            period_text = "Q3 2024"
            if ftype == F10Type.QUARTERLY:
                ftype = "QUARTERLY"
        else:
            report_date = "2023-12-31"
            fiscal_year = 2023
            period_text = "FY2023"
        item_list = []
        for idx, (name, base_val) in enumerate(items_def):
            scale = 1.0 + ((seed % 200) - 100) / 1000.0
            item_list.append(
                {
                    "field_id": idx + 1,
                    "display_name": name,
                    "data": round(base_val * scale, 2),
                    "yoy": round(((seed + idx * 17) % 300 - 100) / 10.0, 2),
                    "qoq": round(((seed + idx * 29) % 200 - 80) / 10.0, 2),
                }
            )
        report_list = [
            {
                "date_time": 0,
                "date_time_str": report_date,
                "fiscal_year": fiscal_year,
                "financial_type": ftype,
                "period_text": period_text,
                "currency_info": currency,
                "currency_code": currency,
                "accounting_standards": "IFRS",
                "auditor_report": "",
                "item_list": item_list,
            }
        ]
        return RET_OK, {
            "structure_list": structure_list,
            "report_list": report_list,
            "next_key": "-1",
        }

    def get_financials_revenue_breakdown(
        self, code, date=None, financial_type=None, currency_code=None, **kwargs
    ):
        if not code:
            return RET_ERROR, "code is required"
        seed = _seed(code)
        return RET_OK, {
            "period": "FY2023",
            "currency_code": currency_code or _currency_for(code),
            "breakdown_list": [
                {
                    "name": "Main Business",
                    "revenue": round(1000.0 * (1 + (seed % 200) / 1000.0), 2),
                    "ratio": 72.5,
                },
                {
                    "name": "Other Business",
                    "revenue": round(380.0 * (1 + (seed % 100) / 1000.0), 2),
                    "ratio": 27.5,
                },
            ],
        }

    def get_search_news(self, keyword, max_count=10, news_sub_type=NewsSubType.ALL):
        if not keyword:
            return RET_ERROR, "keyword is required"
        try:
            limit = max(1, int(max_count))
        except (TypeError, ValueError):
            limit = 10
        limit = min(limit, 20)
        seed = _seed(str(keyword))
        now = datetime.now()
        rows = []
        for i in range(limit):
            ts = now - timedelta(hours=i + 1)
            rows.append(
                {
                    "title": f"{keyword} mock news {i + 1}",
                    "content": f"Mock news content for {keyword} #{i + 1}.",
                    "news_sub_type": news_sub_type if news_sub_type != NewsSubType.ALL else "NEWS",
                    "source": "Mock Futu News",
                    "publish_time": ts.strftime("%Y-%m-%d %H:%M:%S"),
                    "view_count": 1000 + (seed + i * 37) % 9000,
                    "related_securities": [f"US.{keyword}"],
                    "url": f"https://mock.news.local/futu/{keyword}/{i + 1}",
                }
            )
        columns = [
            "title", "content", "news_sub_type", "source", "publish_time",
            "view_count", "related_securities", "url",
        ]
        return RET_OK, pd.DataFrame(rows, columns=columns)
