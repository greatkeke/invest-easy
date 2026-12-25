import asyncio
from unittest.mock import AsyncMock, Mock, patch

import pytest
from sqlalchemy.ext.asyncio import AsyncSession

from app.infrastructure.futu_api_service import FutuApiService
from app.services.market_service import MarketService
from app.services.watchlist_service import WatchlistService


class TestMarketService:
    """Test cases for MarketService class."""

    @pytest.fixture
    def mock_session(self):
        """Create a mock database session."""
        return AsyncMock(spec=AsyncSession)

    @pytest.fixture
    def mock_futu_service(self):
        """Create a mock Futu API service."""
        return Mock(spec=FutuApiService)

    @pytest.fixture
    def mock_watchlist_service(self):
        """Create a mock watchlist service."""
        return Mock(spec=WatchlistService)

    @pytest.fixture
    def market_service(self, mock_futu_service, mock_watchlist_service, mock_session):
        """Create an instance of MarketService with mocked dependencies."""
        return MarketService(
            futu_api_svc=mock_futu_service,
            watch_list_svc=mock_watchlist_service,
            session=mock_session,
        )

    def test_get_market_snapshot_empty_list(self, market_service, mock_futu_service):
        result = asyncio.run(market_service.get_market_snapshot([]))

        assert result == []
        mock_futu_service.get_market_snapshot.assert_not_called()

    def test_get_market_snapshot_uses_futu_for_all_markets(
        self, market_service, mock_futu_service
    ):
        mock_futu_response = [
            {"code": "US.AAPL", "name": "Apple", "last_price": 150.0},
            {"code": "HK.00700", "name": "Tencent", "last_price": 300.0},
        ]
        mock_futu_service.get_market_snapshot.return_value = mock_futu_response

        code_list = ["US.AAPL", "HK.00700"]
        result = asyncio.run(market_service.get_market_snapshot(code_list))

        assert result == mock_futu_response
        mock_futu_service.get_market_snapshot.assert_called_once_with(
            code_list=code_list
        )

    def test_get_market_snapshot_futu_error_returns_empty(
        self, market_service, mock_futu_service
    ):
        mock_futu_service.get_market_snapshot.side_effect = Exception("Futu API error")

        result = asyncio.run(market_service.get_market_snapshot(["US.AAPL"]))

        assert result == []

    @patch("app.services.market_service.asyncify")
    def test_get_rt_data_uses_futu_for_us_stock(
        self, mock_asyncify, market_service, mock_futu_service
    ):
        mock_rt_data = [{"time": "2023-01-01 10:00:00", "cur_price": 151.0}]
        mock_futu_service.get_rt_data.return_value = mock_rt_data
        mock_asyncify.return_value = AsyncMock(return_value=mock_rt_data)

        result = asyncio.run(market_service.get_rt_data("US.AAPL"))

        assert result == mock_rt_data
        mock_asyncify.assert_called_once_with(mock_futu_service.get_rt_data)
        mock_asyncify.return_value.assert_awaited_once_with(code="US.AAPL")

    @patch("app.services.market_service.asyncify")
    def test_get_rt_data_uses_futu_for_non_us_stock(
        self, mock_asyncify, market_service, mock_futu_service
    ):
        mock_rt_data = [{"time": "2023-01-01 10:00:00", "cur_price": 300.0}]
        mock_futu_service.get_rt_data.return_value = mock_rt_data
        mock_asyncify.return_value = AsyncMock(return_value=mock_rt_data)

        result = asyncio.run(market_service.get_rt_data("HK.00700"))

        assert result == mock_rt_data
        mock_asyncify.assert_called_once_with(mock_futu_service.get_rt_data)
        mock_asyncify.return_value.assert_awaited_once_with(code="HK.00700")


if __name__ == "__main__":
    pytest.main([__file__])
