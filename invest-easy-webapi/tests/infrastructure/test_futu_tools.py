from unittest.mock import MagicMock, patch

import pandas as pd
import pytest

from futu import AuType, F10Type, KLType, RET_ERROR, RET_OK

from app.infrastructure import futu_tools
from app.infrastructure.futu_tools import (
    QueryStockFinacialReport,
    QueryStockHistoricalData,
    QueryStockNews,
    QueryStockPeerComparison,
    QueryStockSpotData,
    QueryStockValue,
    get_stock_financial_report,
    get_stock_historical_data,
    get_stock_news,
    get_stock_peer_comparison,
    get_stock_spot_data,
    get_stock_value,
    normalize_futu_code,
)


@pytest.fixture
def mock_quote_ctx():
    ctx = MagicMock()
    ctx.close = MagicMock()
    with patch.object(futu_tools, "_open_quote_ctx", return_value=ctx):
        yield ctx


class TestNormalizeFutuCode:
    @pytest.mark.parametrize(
        "symbol, expected",
        [
            ("600000", "SH.600000"),
            ("688001", "SH.688001"),
            ("000001", "SZ.000001"),
            ("300750", "SZ.300750"),
            ("00700", "HK.00700"),
            ("AAPL", "US.AAPL"),
            ("SH600000", "SH.600000"),
            ("SZ000001", "SZ.000001"),
            ("HK00700", "HK.00700"),
            ("USTSLA", "US.TSLA"),
            ("SH.600000", "SH.600000"),
            ("US.AAPL", "US.AAPL"),
            ("105.AAPL", "US.AAPL"),
            ("BRK.A", "US.BRK.A"),
        ],
    )
    def test_normalize_futu_code(self, symbol, expected):
        assert normalize_futu_code(symbol) == expected

    @pytest.mark.parametrize("symbol", ["", "   ", None, "1234"])
    def test_normalize_invalid_code(self, symbol):
        assert normalize_futu_code(symbol) is None


class TestFutuHistoricalData:
    def test_historical_data_mapping(self, mock_quote_ctx):
        df = pd.DataFrame(
            [
                {
                    "time_key": "2024-01-02 00:00:00",
                    "open": 10.0,
                    "close": 11.0,
                    "high": 11.5,
                    "low": 9.5,
                    "volume": 1000,
                    "turnover": 10500.0,
                    "turnover_rate": 1.2,
                    "change_rate": 8.0,
                    "last_close": 10.0,
                }
            ]
        )
        mock_quote_ctx.request_history_kline.return_value = (RET_OK, df, None)

        result = get_stock_historical_data("600000", "20240101", "20240131", "qfq", "daily")

        assert result["symbol"] == "600000"
        assert result["market"] == "A"
        assert result["period"] == "daily"
        assert result["adjust"] == "qfq"
        assert result["total_records"] == 1
        record = result["data"][0]
        assert record["date"] == "2024-01-02 00:00:00"
        assert record["open"] == 10.0
        assert record["close"] == 11.0
        assert record["change_amount"] == pytest.approx(1.0)
        assert record["change_percent"] == pytest.approx(8.0)
        assert record["amplitude"] == pytest.approx(20.0)
        assert record["volume"] == 1000
        assert record["turnover_rate"] == 1.2

        kwargs = mock_quote_ctx.request_history_kline.call_args.kwargs
        assert kwargs["code"] == "SH.600000"
        assert kwargs["start"] == "2024-01-01"
        assert kwargs["end"] == "2024-01-31"
        assert kwargs["ktype"] == KLType.K_DAY
        assert kwargs["autype"] == AuType.QFQ
        mock_quote_ctx.close.assert_called_once()

    def test_historical_data_auto_period_and_adjust(self, mock_quote_ctx):
        mock_quote_ctx.request_history_kline.return_value = (RET_OK, pd.DataFrame(), None)

        get_stock_historical_data("AAPL", "20230101", "20241231", "", "auto")

        kwargs = mock_quote_ctx.request_history_kline.call_args.kwargs
        assert kwargs["code"] == "US.AAPL"
        assert kwargs["ktype"] == KLType.K_MON
        assert kwargs["autype"] == AuType.NONE

    def test_historical_data_futu_error(self, mock_quote_ctx):
        mock_quote_ctx.request_history_kline.return_value = (RET_ERROR, "boom", None)

        result = get_stock_historical_data("AAPL", "20240101", "20240131")

        assert "error" in result
        assert result["symbol"] == "AAPL"

    def test_historical_data_invalid_dates(self):
        with pytest.raises(ValueError):
            get_stock_historical_data("AAPL", "2024-01-01", "20240131")


class TestFutuSpotData:
    def test_spot_data_mapping(self, mock_quote_ctx):
        df = pd.DataFrame(
            [
                {
                    "last_price": 150.0,
                    "open_price": 148.0,
                    "high_price": 152.0,
                    "low_price": 147.0,
                    "prev_close_price": 145.0,
                    "volume": 100000,
                    "turnover": 15000000.0,
                    "turnover_rate": 0.5,
                    "pe_ratio": 30.0,
                    "pe_ttm_ratio": 28.0,
                    "pb_ratio": 5.0,
                    "earning_per_share": 5.5,
                    "net_asset_per_share": 30.0,
                    "issued_shares": 1000000,
                    "outstanding_shares": 900000,
                    "total_market_val": 150000000.0,
                    "circular_market_val": 135000000.0,
                    "dividend_ttm": 1.0,
                    "dividend_ratio_ttm": 0.7,
                    "update_time": "2024-01-02 10:00:00",
                }
            ]
        )
        mock_quote_ctx.get_market_snapshot.return_value = (RET_OK, df)

        result = get_stock_spot_data("US.AAPL")

        assert result["symbol"] == "US.AAPL"
        assert result["current_price"] == 150.0
        assert result["open"] == 148.0
        assert result["previous_close"] == 145.0
        assert result["change_amount"] == pytest.approx(5.0)
        assert result["change_percent"] == pytest.approx(5.0 / 145.0 * 100)
        assert result["pe_ttm"] == 28.0
        assert result["pb_ratio"] == 5.0
        assert result["currency"] == "美元"
        assert result["units"]["current_price"] == "美元"
        mock_quote_ctx.get_market_snapshot.assert_called_once_with(["US.AAPL"])
        mock_quote_ctx.close.assert_called_once()

    def test_spot_data_error(self, mock_quote_ctx):
        mock_quote_ctx.get_market_snapshot.return_value = (RET_ERROR, "boom")

        result = get_stock_spot_data("00700")

        assert "error" in result
        assert result["symbol"] == "00700"


class TestFutuFinancialReport:
    def test_us_financial_report_mapping(self, mock_quote_ctx):
        statement = {
            "structure_list": [
                {"field_id": 1, "display_name": "Revenue"},
                {"field_id": 2, "display_name": "Net Income"},
            ],
            "report_list": [
                {
                    "date_time": 0,
                    "date_time_str": "2023-12-31",
                    "fiscal_year": 2023,
                    "financial_type": "ANNUAL",
                    "period_text": "FY2023",
                    "currency_code": "USD",
                    "item_list": [
                        {"field_id": 1, "display_name": "Revenue", "data": 100.0, "yoy": 10.0},
                        {"field_id": 2, "display_name": "Net Income", "data": 20.0},
                    ],
                }
            ],
            "next_key": "-1",
        }
        mock_quote_ctx.get_financials_statements.return_value = (RET_OK, statement)
        mock_quote_ctx.get_financials_revenue_breakdown.return_value = (
            RET_OK,
            {"period": "FY2023", "breakdown_list": []},
        )

        result = get_stock_financial_report("AAPL", "利润表", "年报")

        assert result["stock"] == "AAPL"
        assert result["symbol"] == "利润表"
        assert result["indicator"] == "年报"
        assert result["total_records"] == 2
        assert result["report_dates"] == ["2023-12-31"]
        items = result["report_data"]["2023-12-31"]
        assert items[0]["item_name"] == "Revenue"
        assert items[0]["amount"] == 100.0
        assert items[0]["std_item_code"] == 1
        assert items[0]["report_type"] == "ANNUAL"
        assert result["currency_code"] == "USD"
        assert result["revenue_breakdown"]["period"] == "FY2023"

        kwargs = mock_quote_ctx.get_financials_statements.call_args.kwargs
        assert kwargs["code"] == "US.AAPL"
        assert kwargs["statement_type"] == 1
        assert kwargs["financial_type"] == F10Type.ANNUAL

    def test_a_share_financial_report_combines_statements(self, mock_quote_ctx):
        def fake_statement(**kwargs):
            statement_type = kwargs["statement_type"]
            return (
                RET_OK,
                {
                    "report_list": [
                        {
                            "date_time_str": "2023-12-31",
                            "fiscal_year": 2023,
                            "financial_type": "ANNUAL",
                            "period_text": "FY2023",
                            "currency_code": "CNY",
                            "item_list": [
                                {
                                    "field_id": statement_type,
                                    "display_name": f"item-{statement_type}",
                                    "data": 100.0,
                                }
                            ],
                        }
                    ]
                },
            )

        mock_quote_ctx.get_financials_statements.side_effect = fake_statement
        mock_quote_ctx.get_financials_revenue_breakdown.return_value = (RET_OK, {})

        result = get_stock_financial_report("600000", "按报告期", "按年度")

        assert result["symbol"] == "600000"
        assert result["indicator"] == "按年度"
        assert result["balance_sheet"]["total_records"] == 1
        assert result["income_statement"]["total_records"] == 1
        assert result["cash_flow"]["total_records"] == 1
        assert result["balance_sheet"]["records"][0]["item_name"] == "item-2"
        assert result["income_statement"]["records"][0]["item_name"] == "item-1"
        assert result["cash_flow"]["records"][0]["item_name"] == "item-3"
        assert mock_quote_ctx.get_financials_statements.call_count == 3
        mock_quote_ctx.close.assert_called_once()

    def test_financial_report_error(self, mock_quote_ctx):
        mock_quote_ctx.get_financials_statements.return_value = (RET_ERROR, "boom")

        result = get_stock_financial_report("AAPL")

        assert "error" in result
        assert result["stock"] == "AAPL"


class TestFutuUnsupportedTools:
    def test_stock_value_returns_empty_structure(self):
        result = get_stock_value("600000")

        assert result["symbol"] == "600000"
        assert result["data"] == []
        assert result["total_records"] == 0
        assert result["pe_ttm"] is None
        assert "error" not in result

    @pytest.mark.parametrize(
        "symbol, expected_market",
        [("600000", "A股"), ("00700", "港股"), ("AAPL", "美股")],
    )
    def test_peer_comparison_returns_empty_structure(self, symbol, expected_market):
        result = get_stock_peer_comparison(symbol)

        assert result["symbol"] == symbol
        assert result["market"] == expected_market
        for key in (
            "growth_comparison",
            "valuation_comparison",
            "dupont_comparison",
            "scale_comparison",
        ):
            assert result[key]["comparison_data"] == []
        assert "error" not in result


class TestFutuNews:
    def test_news_mapping(self, mock_quote_ctx):
        df = pd.DataFrame(
            [
                {
                    "title": "Apple news",
                    "news_sub_type": "NEWS",
                    "source": "Reuters",
                    "publish_time": "2024-01-02 10:00:00",
                    "view_count": 123,
                    "related_securities": ["US.AAPL"],
                    "url": "https://example.com/1",
                }
            ]
        )
        mock_quote_ctx.get_search_news.return_value = (RET_OK, df)

        result = get_stock_news("AAPL")

        assert result["symbol"] == "AAPL"
        assert result["total_count"] == 1
        news = result["news"][0]
        assert news["title"] == "Apple news"
        assert news["keywords"] == "US.AAPL"
        assert news["source"] == "Reuters"
        assert news["url"] == "https://example.com/1"
        assert news["content"] == ""
        mock_quote_ctx.get_search_news.assert_called_once()
        assert mock_quote_ctx.get_search_news.call_args.kwargs["keyword"] == "AAPL"
        mock_quote_ctx.close.assert_called_once()

    def test_news_error_returns_empty_list(self, mock_quote_ctx):
        mock_quote_ctx.get_search_news.return_value = (RET_ERROR, "boom")

        result = get_stock_news("00700")

        assert "error" in result
        assert result["news"] == []
        assert result["total_count"] == 0


class TestToolErrorHandling:
    def test_tool_catches_exceptions(self):
        with patch.object(
            futu_tools, "get_stock_historical_data", side_effect=RuntimeError("boom")
        ), patch.object(futu_tools, "read_file", return_value=""), patch.object(
            futu_tools, "write_file"
        ):
            result = QueryStockHistoricalData.func(
                symbol="AAPL",
                start_date="20240101",
                end_date="20240131",
            )

        assert "error" in result
        assert result["symbol"] == "AAPL"

    def test_tool_returns_empty_peer_comparison(self):
        with patch.object(futu_tools, "read_file", return_value=""), patch.object(
            futu_tools, "write_file"
        ):
            result = QueryStockPeerComparison.func(symbol="AAPL")

        assert result["symbol"] == "AAPL"
        assert result["growth_comparison"]["comparison_data"] == []

    def test_tool_empty_stock_validation_returns_error(self):
        result = QueryStockFinacialReport.func(stock="")
        assert "error" in result

    def test_value_and_news_tools_do_not_raise(self):
        with patch.object(futu_tools, "read_file", return_value=""), patch.object(
            futu_tools, "write_file"
        ):
            value = QueryStockValue.func(symbol="600000")
            with patch.object(
                futu_tools, "get_stock_news", side_effect=RuntimeError("boom")
            ):
                news = QueryStockNews.func(symbol="AAPL")

        assert value["data"] == []
        assert "error" in news
        assert news["news"] == []

    def test_spot_tool_returns_error_on_failure(self):
        with patch.object(
            futu_tools, "get_stock_spot_data", side_effect=RuntimeError("boom")
        ), patch.object(futu_tools, "read_file", return_value=""), patch.object(
            futu_tools, "write_file"
        ):
            result = QueryStockSpotData.func(symbol="AAPL")

        assert "error" in result
