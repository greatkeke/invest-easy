from typing import Annotated, List
from uuid import UUID
from asyncer import asyncify
from fastapi import Depends
from ..infrastructure.futu_api_service import FutuApiService
from sqlalchemy.ext.asyncio import AsyncSession
from ..infrastructure.db import get_async_session
from sqlalchemy import or_, select
from ..domain.instruments import Instrument
from ..domain.positions import Position
from ..domain.accounts import UserAccount
from ..services.watchlist_service import WatchlistService
import logging


class MarketService:
    def __init__(
        self,
        futu_api_svc: Annotated[FutuApiService, Depends(FutuApiService)],
        watch_list_svc: Annotated[WatchlistService, Depends(WatchlistService)],
        session: Annotated[AsyncSession, Depends(get_async_session)],
    ):
        self.futu_api_svc = futu_api_svc
        self.watch_list_svc = watch_list_svc
        self.session = session

    async def get_market_snapshot(self, code_list: List[str]) -> List[dict]:
        """
        Get market snapshot data for a list of stock codes from Futu API.

        Args:
            code_list: List of stock codes (e.g. ['US.AAPL', 'HK.00700'])

        Returns:
            List of dicts containing market snapshot data

        Raises:
            ValueError: If input parameters are invalid
        """
        if not code_list:
            return []

        try:
            return self.futu_api_svc.get_market_snapshot(code_list=code_list)
        except Exception as e:
            logging.error(f"Failed to get market snapshots from Futu API: {str(e)}")
            return []

    async def get_rt_data(self, code: str):
        """
        Get real-time tick data for a stock from Futu API

        Args:
            code: Stock code (e.g. 'HK.00700')

        Returns:
            List of dicts containing real-time tick data
        """
        return await asyncify(self.futu_api_svc.get_rt_data)(code=code)

    async def search_stocks(self, query: str):
        """
        Search stocks by name or code

        Args:
            query: Stock name or code to search for
            market: Market to search in (default: 'HK')

        Returns:
            List of dicts containing matching stocks
        """

        stmt = (
            select(Instrument)
            .where(
                or_(
                    Instrument.code.ilike(f"%{query}%"),
                    Instrument.name.ilike(f"%{query}%"),
                ),
                Instrument.is_active == True,
            )
            .limit(10)
        )

        result = await self.session.execute(stmt)
        instruments = result.scalars().all()

        return [
            {
                "code": instrument.code,
                "name": instrument.name,
                "type": instrument.stock_type,
                "exchange": instrument.exchange_type,
            }
            for instrument in instruments
        ]

    async def get_user_instruments(
        self,
        user_id: UUID,
    ):
        """
        Get all instruments for a user including positions and watchlist

        Args:
            user_id: User ID to fetch instruments for

        Returns:
            List of dicts containing instrument code and name
        """
        # Get positions' instruments
        instrument_result = await self.session.execute(
            select(Instrument)
            .join(UserAccount, UserAccount.id == Position.user_account_id)
            .join(Position, Instrument.id == Position.instrument_id)
            .where(
                UserAccount.user_id == user_id,
                UserAccount.is_active == True,
                Position.is_active == True,
                Instrument.is_active == True,
            )
        )
        position_instruments = [
            {"code": instrument.code, "name": instrument.name}
            for instrument in instrument_result.scalars().all()
        ]

        # Get watchlist instruments
        watchlist_instruments = [
            {"code": item["code"], "name": item["name"]}
            for item in await self.watch_list_svc.get_watchlist(user_id)
        ]

        # Combine and deduplicate by code
        return list(
            {
                i["code"]: i for i in position_instruments + watchlist_instruments
            }.values()
        )

    def _get_ccy_from_market(self, market: str) -> str:
        """
        Get currency code from market code.
        
        Args:
            market: Market code (e.g. 'HK', 'US', 'SH', 'SZ')
            
        Returns:
            Currency code (e.g. 'HKD', 'USD', 'CNH')
        """
        market_to_ccy = {
            'HK': 'HKD',
            'US': 'USD',
            'SH': 'CNH',
            'SZ': 'CNH'
        }
        return market_to_ccy.get(market.upper(), market.upper())

    async def get_instrument_by_code(self, code: str) -> dict | None:
        """
        Get instrument by code with computed ccy property.
        
        Args:
            code: Instrument code (e.g. 'HK.00700')
            
        Returns:
            Dict containing instrument data with ccy property
        """
        try:
            # Query instrument from database
            stmt = select(Instrument).where(
                Instrument.code == code,
                Instrument.is_active == True
            ).limit(1)
            
            result = await self.session.execute(stmt)
            instrument = result.scalar_one_or_none()
            
            if not instrument:
                return None
                
            # Convert instrument to dict and add ccy property
            instrument_data = {
                "id": str(instrument.id),
                "code": instrument.code,
                "name": instrument.name,
                "market": instrument.market,
                "ccy": self._get_ccy_from_market(instrument.market),
                "lot_size": instrument.lot_size,
                "stock_type": instrument.stock_type,
                "stock_child_type": instrument.stock_child_type,
                "stock_owner": instrument.stock_owner,
                "option_type": instrument.option_type,
                "strike_time": instrument.strike_time.isoformat() if instrument.strike_time else None,
                "strike_price": instrument.strike_price,
                "suspension": instrument.suspension,
                "listing_date": instrument.listing_date.isoformat() if instrument.listing_date else None,
                "stock_id": instrument.stock_id,
                "delisting": instrument.delisting,
                "index_option_type": instrument.index_option_type,
                "main_contract": instrument.main_contract,
                "last_trade_time": instrument.last_trade_time.isoformat() if instrument.last_trade_time else None,
                "exchange_type": instrument.exchange_type,
                "updated_at": instrument.updated_at.isoformat() if instrument.updated_at else None
            }
            
            # Remove None values
            instrument_data = {
                k: v for k, v in instrument_data.items() if v is not None
            }
            
            return instrument_data
            
        except Exception as e:
            import logging
            logging.error(f"Failed to get instrument by code {code}: {str(e)}")
            return None
