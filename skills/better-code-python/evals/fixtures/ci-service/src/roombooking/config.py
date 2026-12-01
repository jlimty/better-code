"""Settings, read from the environment when the app is built (never at import)."""

import os
from collections.abc import Mapping
from dataclasses import dataclass


class ConfigError(RuntimeError):
    """A required setting is missing."""


@dataclass(frozen=True)
class Settings:
    database_url: str


def load_settings(env: Mapping[str, str] | None = None) -> Settings:
    source = os.environ if env is None else env
    try:
        return Settings(database_url=source["DATABASE_URL"])
    except KeyError as exc:
        raise ConfigError("DATABASE_URL is not set") from exc
