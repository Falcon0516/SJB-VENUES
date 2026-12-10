"""Append-only audit log module."""

from app.modules.audit.service import log, log_event

__all__ = ["log", "log_event"]
