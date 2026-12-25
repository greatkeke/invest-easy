# Testing Guide

This document explains how to run and manage tests for the InvestEasy Web API.

## Running Tests

All tests use mocked Futu OpenD responses, so they do not require a running OpenD instance or network access.

```bash
# Run all tests
cd invest-easy-webapi
uv sync --python 3.15
uv run --python 3.15 pytest -q

# Run specific test file
uv run --python 3.15 pytest tests/infrastructure/test_futu_tools.py

# Run specific test class
uv run --python 3.15 pytest tests/infrastructure/test_futu_tools.py::TestFutuTools

# Run specific test method
uv run --python 3.15 pytest tests/infrastructure/test_futu_tools.py::TestFutuTools::test_normalize_futu_code

# Run with verbose output
uv run --python 3.15 pytest -v

# Run with coverage
uv run --python 3.15 pytest --cov=app --cov-report=html
```

## Test Structure

```
tests/
├── README.md
├── infrastructure/
│   ├── test_futu_tools.py    # Tests for Futu-based report tools and data mapping
│   └── test_llm_factory.py   # Tests for report LLM configuration
└── services/
    └── test_market_service.py  # Tests for market snapshot/rt-data service
```

## Writing New Tests

1. Create test files in the appropriate subdirectory under `tests/`
2. Name test files with `test_` prefix
3. Name test classes with `Test` prefix
4. Name test methods with `test_` prefix
5. Use pytest fixtures and parametrization where appropriate
6. Mock `OpenQuoteContext` or Futu service calls; never depend on a real OpenD connection

Example test structure:

```python
import pytest


class TestExample:
    def test_something(self):
        assert True
```

## Test Dependencies

Test dependencies are declared in the `dev` dependency group in `pyproject.toml` and installed by `uv sync --python 3.15`.

## Continuous Integration

Tests are run automatically in CI/CD pipelines. Ensure all tests pass before pushing changes.

## Troubleshooting

### Tests Not Discovered
1. Verify pytest is installed in the uv environment
2. Check `pytest.ini` configuration
3. Try running `uv run --python 3.15 pytest --collect-only` to see if pytest can find tests

### Import Errors
1. Ensure you are running tests from the `invest-easy-webapi` directory
2. Run tests through `uv run --python 3.15 ...`
3. Check that `__init__.py` files exist in package directories

### Async Test Issues
1. Tests use `pytest-asyncio` plugin
2. Async tests should be marked as `async def`
3. Asyncio mode is currently set to strict
