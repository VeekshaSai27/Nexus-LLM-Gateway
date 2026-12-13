from functools import lru_cache

from app.providers.gemini import GeminiProvider


@lru_cache
def get_provider(provider_name: str):

    provider_name = provider_name.lower()

    if provider_name == "gemini":
        return GeminiProvider()

    raise ValueError(
        f"Unsupported provider: {provider_name}"
    )