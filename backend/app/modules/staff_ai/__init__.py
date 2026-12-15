"""Staff & Principal AI decision support, calendar summarizer, and structured block formatter."""

from app.modules.staff_ai.formatter import (
    AiFormattedBlock,
    blocks_to_markdown,
    structure_markdown_to_blocks,
)

__all__ = [
    "AiFormattedBlock",
    "blocks_to_markdown",
    "structure_markdown_to_blocks",
]
