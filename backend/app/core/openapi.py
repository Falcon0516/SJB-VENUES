"""Export FastAPI OpenAPI JSON specification."""

import argparse
import json
from pathlib import Path

from app.main import create_app


def _default_output_path() -> Path:
    docs_in_container = Path("/docs")
    repo_docs = Path(__file__).resolve().parents[3] / "docs"
    base_docs = repo_docs if (repo_docs.exists() or not docs_in_container.exists()) else docs_in_container
    return base_docs / "api" / "openapi.json"


def export_openapi_schema(output_path: Path | None = None) -> Path:
    app = create_app()
    schema = app.openapi()
    target = output_path or _default_output_path()
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_text(json.dumps(schema, indent=2) + "\n", encoding="utf-8")
    return target


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Export SJB Venue Hub OpenAPI schema.")
    parser.add_argument("--output", type=Path, default=None, help="Output file path")
    parser.add_argument("--stdout", action="store_true", help="Print schema to stdout instead")
    args = parser.parse_args()
    if args.stdout:
        print(json.dumps(create_app().openapi(), indent=2))
    else:
        written = export_openapi_schema(args.output)
        print(f"Exported OpenAPI schema to {written}")
