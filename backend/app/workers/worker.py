"""ARQ worker entrypoint for SJB Venue Hub background jobs."""

from typing import Any

from arq.connections import RedisSettings
from arq.worker import Worker, func

from app.core.config import get_settings
from app.core.logging import configure_logging, get_logger

logger = get_logger("app.workers.worker")


async def heartbeat(ctx: dict[Any, Any], *_args: Any, **_kwargs: Any) -> str:
    """Lightweight worker health job."""
    _ = ctx
    return "ok"


async def on_startup(ctx: dict[str, Any]) -> None:
    configure_logging(get_settings().log_level)
    ctx["settings"] = get_settings()
    logger.info("arq_worker_started")


async def on_shutdown(ctx: dict[Any, Any]) -> None:
    _ = ctx
    logger.info("arq_worker_stopped")


class WorkerSettings:
    functions = [func(heartbeat)]
    on_startup = on_startup
    on_shutdown = on_shutdown

    @staticmethod
    def redis_settings() -> RedisSettings:
        return RedisSettings.from_dsn(get_settings().redis_url)


def run_worker() -> None:
    settings = get_settings()
    configure_logging(settings.log_level)
    worker = Worker(
        functions=WorkerSettings.functions,
        on_startup=WorkerSettings.on_startup,
        on_shutdown=WorkerSettings.on_shutdown,
        redis_settings=RedisSettings.from_dsn(settings.redis_url),
    )
    worker.run()


if __name__ == "__main__":
    run_worker()
