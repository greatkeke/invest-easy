"""Inject local mock endpoints into third-party clients via PYTHONPATH.

Loaded automatically by Python at interpreter startup when this directory is on
PYTHONPATH. Patches newsapi.const URL constants (newsapi_client references
const.TOP_HEADLINES_URL etc. at call time).
"""
import os

_MOCK_BASE = os.environ.get("MOCK_BASE_URL", "http://127.0.0.1:9100").rstrip("/")

try:
    import newsapi.const as _newsapi_const

    _newsapi_const.TOP_HEADLINES_URL = f"{_MOCK_BASE}/v2/top-headlines"
    _newsapi_const.EVERYTHING_URL = f"{_MOCK_BASE}/v2/everything"
    _newsapi_const.SOURCES_URL = f"{_MOCK_BASE}/v2/sources"
except Exception:
    # newsapi may not be installed in every interpreter using this PYTHONPATH.
    pass
