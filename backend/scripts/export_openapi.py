"""Export, validate, and generate Dart Dio client from the SJB Venue Hub OpenAPI 3.1 spec."""

from __future__ import annotations

import argparse
import hashlib
import importlib
import json
import pkgutil
import re
import sys
from pathlib import Path
from typing import Any

_BACKEND_ROOT = Path(__file__).resolve().parents[1]
if str(_BACKEND_ROOT) not in sys.path:
    sys.path.insert(0, str(_BACKEND_ROOT))

_DART_KEYWORDS = frozenset(
    {
        "abstract",
        "as",
        "assert",
        "async",
        "await",
        "base",
        "break",
        "case",
        "catch",
        "class",
        "const",
        "continue",
        "covariant",
        "default",
        "deferred",
        "do",
        "dynamic",
        "else",
        "enum",
        "export",
        "extends",
        "extension",
        "external",
        "factory",
        "false",
        "final",
        "finally",
        "for",
        "Function",
        "get",
        "hide",
        "if",
        "implements",
        "import",
        "in",
        "interface",
        "is",
        "late",
        "library",
        "mixin",
        "new",
        "null",
        "of",
        "on",
        "operator",
        "part",
        "required",
        "rethrow",
        "return",
        "sealed",
        "set",
        "show",
        "static",
        "super",
        "switch",
        "sync",
        "this",
        "throw",
        "true",
        "try",
        "type",
        "typedef",
        "var",
        "void",
        "when",
        "while",
        "with",
        "yield",
    }
)


def _repo_root() -> Path:
    resolved = Path(__file__).resolve()
    return resolved.parents[2] if len(resolved.parents) > 2 else resolved.parents[1]


def _default_output_path() -> Path:
    docs_in_container = Path("/docs")
    repo_docs = _repo_root() / "docs"
    base_docs = (
        repo_docs if (repo_docs.exists() or not docs_in_container.exists()) else docs_in_container
    )
    return base_docs / "api" / "openapi.json"


def _default_dart_out_dir() -> Path:
    return _repo_root() / "packages" / "api_client" / "lib" / "src" / "generated"


def _existing_route_keys(app: Any) -> set[tuple[str, str]]:
    keys: set[tuple[str, str]] = set()
    schema_paths = app.openapi().get("paths", {})
    for path, methods_map in schema_paths.items():
        if isinstance(methods_map, dict):
            for m in methods_map:
                keys.add((m.upper(), path))
    return keys


def _discover_unmounted_routers(app: Any, api_prefix: str) -> list[str]:
    """Safely discover and mount module routers not yet wired into app.main."""
    from fastapi import APIRouter
    from fastapi.routing import APIRoute

    import app.modules as modules_pkg

    existing = _existing_route_keys(app)
    mounted_modules: list[str] = []

    for mod_info in sorted(pkgutil.iter_modules(modules_pkg.__path__), key=lambda m: m.name):
        mod_name = f"app.modules.{mod_info.name}.router"
        try:
            mod = importlib.import_module(mod_name)
        except Exception:
            continue

        seen_router_ids: set[int] = set()
        for attr_val in vars(mod).values():
            if not isinstance(attr_val, APIRouter) or id(attr_val) in seen_router_ids:
                continue
            seen_router_ids.add(id(attr_val))

            non_dup_routes: list[APIRoute] = []
            for r in attr_val.routes:
                if not isinstance(r, APIRoute):
                    continue
                full_path = f"{api_prefix.rstrip('/')}/{r.path.lstrip('/')}"
                route_keys = {(m.upper(), full_path) for m in (r.methods or set())}
                if route_keys and not (route_keys & existing):
                    non_dup_routes.append(r)
                    existing.update(route_keys)

            if non_dup_routes:
                if len(non_dup_routes) == len(
                    [r for r in attr_val.routes if isinstance(r, APIRoute)]
                ):
                    app.include_router(attr_val, prefix=api_prefix)
                else:
                    filtered = APIRouter()
                    for r in non_dup_routes:
                        filtered.routes.append(r)
                    app.include_router(filtered, prefix=api_prefix)
                mounted_modules.append(mod_info.name)

    return sorted(set(mounted_modules))


def _stable_operation_id(method: str, path: str, current_op_id: str | None) -> str:
    if current_op_id and (
        "_api_v1_" not in current_op_id
        and current_op_id not in {"healthz_healthz_get", "readyz_readyz_get"}
    ):
        return current_op_id

    clean_path = path.removeprefix("/api/v1").strip("/")
    if not clean_path:
        clean_path = "root"
    segments = [
        re.sub(r"[^a-zA-Z0-9]+", "_", seg.strip("{}"))
        for seg in clean_path.split("/")
        if seg
    ]
    action_map = {
        "GET": "get",
        "POST": "create",
        "PUT": "update",
        "PATCH": "patch",
        "DELETE": "delete",
    }
    suffix = action_map.get(method.upper(), method.lower())
    base = "_".join(s for s in segments if s).lower()
    return f"{base}_{suffix}"


def _enrich_schema(schema: dict[str, Any]) -> dict[str, Any]:
    components = schema.setdefault("components", {})
    schemas = components.setdefault("schemas", {})

    if "ErrorResponse" not in schemas:
        schemas["ErrorResponse"] = {
            "type": "object",
            "title": "ErrorResponse",
            "required": ["code", "message", "details"],
            "properties": {
                "code": {"type": "string", "example": "SLOT_UNAVAILABLE"},
                "message": {
                    "type": "string",
                    "example": "Requested time range overlaps an active booking.",
                },
                "details": {"type": "object", "additionalProperties": True, "example": {}},
            },
        }

    seen_op_ids: set[str] = set()
    for path, methods_map in sorted(schema.get("paths", {}).items()):
        if not isinstance(methods_map, dict):
            continue
        for method, operation in methods_map.items():
            if method.lower() not in {"get", "post", "put", "patch", "delete"}:
                continue
            if not isinstance(operation, dict):
                continue

            raw_id = operation.get("operationId")
            op_id = _stable_operation_id(method, path, str(raw_id) if raw_id else None)
            if op_id in seen_op_ids:
                op_id = f"{op_id}_{len(seen_op_ids)}"
            seen_op_ids.add(op_id)
            operation["operationId"] = op_id

            if not operation.get("summary"):
                operation["summary"] = op_id.replace("_", " ").capitalize()

            responses = operation.setdefault("responses", {})
            for code in ("401", "403", "422"):
                if code in responses and "content" not in responses[code]:
                    responses[code]["content"] = {
                        "application/json": {
                            "schema": {"$ref": "#/components/schemas/ErrorResponse"}
                        }
                    }

    customiser_parse = (
        schema.get("paths", {}).get("/api/v1/customiser/parse", {}).get("post", {})
    )
    if isinstance(customiser_parse, dict) and "requestBody" in customiser_parse:
        rb_json = customiser_parse["requestBody"].get("content", {}).get("application/json", {})
        if isinstance(rb_json, dict):
            rb_json.setdefault(
                "example",
                {
                    "text": "Need an AC auditorium for 400 guests next Saturday with stage, wireless mics, and projector under Rs 40,000",
                    "mode": "describe",
                },
            )

    return schema


def build_openapi_schema(*, include_unmounted_modules: bool = True) -> dict[str, Any]:
    from app.core.config import get_settings
    from app.main import create_app

    settings = get_settings()
    app = create_app(settings)
    if include_unmounted_modules:
        _discover_unmounted_routers(app, settings.api_prefix)
    schema = app.openapi()
    return _enrich_schema(schema)


def export_openapi_schema(
    output_path: Path | None = None,
    *,
    include_unmounted_modules: bool = True,
) -> Path:
    schema = build_openapi_schema(include_unmounted_modules=include_unmounted_modules)
    target = output_path or _default_output_path()
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_text(json.dumps(schema, indent=2, sort_keys=False) + "\n", encoding="utf-8")
    return target


def check_openapi_schema(
    output_path: Path | None = None,
    *,
    include_unmounted_modules: bool = True,
) -> bool:
    target = output_path or _default_output_path()
    if not target.exists():
        return False
    expected = (
        json.dumps(
            build_openapi_schema(include_unmounted_modules=include_unmounted_modules),
            indent=2,
            sort_keys=False,
        )
        + "\n"
    )
    actual = target.read_text(encoding="utf-8")
    return actual == expected


# ---------------------------------------------------------------------------
# Dart Dio client & DTO code generator (stdlib-only, works on host or CI)
# ---------------------------------------------------------------------------


def _to_pascal(raw: str) -> str:
    parts = [p for p in re.split(r"[^a-zA-Z0-9]+", raw) if p]
    if not parts:
        return "ApiModel"
    out = "".join(p[0].upper() + p[1:] for p in parts)
    if out[0].isdigit():
        out = f"M{out}"
    return out


def _to_camel(raw: str) -> str:
    parts = [p for p in re.split(r"[^a-zA-Z0-9]+", raw) if p]
    if not parts:
        return "field"
    head = parts[0][0].lower() + parts[0][1:]
    tail = "".join(p[0].upper() + p[1:] for p in parts[1:])
    ident = head + tail
    if ident[0].isdigit():
        ident = f"v{ident}"
    if ident in _DART_KEYWORDS or ident in {"toJson", "fromJson", "hashCode", "runtimeType"}:
        ident = f"{ident}Value"
    return ident


def _resolve_dart_type(
    schema_obj: dict[str, Any] | None,
    schemas_map: dict[str, dict[str, Any]],
    class_name_map: dict[str, str],
) -> tuple[str, bool]:
    """Return (dart_type, is_nullable)."""
    if not isinstance(schema_obj, dict):
        return "dynamic", True

    if "$ref" in schema_obj:
        ref_name = str(schema_obj["$ref"]).rsplit("/", 1)[-1]
        if ref_name in class_name_map:
            return class_name_map[ref_name], False
        return "Map<String, dynamic>", False

    if "anyOf" in schema_obj or "oneOf" in schema_obj:
        variants = schema_obj.get("anyOf") or schema_obj.get("oneOf") or []
        non_null = [v for v in variants if isinstance(v, dict) and v.get("type") != "null"]
        has_null = len(non_null) < len(variants)
        if len(non_null) == 1:
            inner_t, _ = _resolve_dart_type(non_null[0], schemas_map, class_name_map)
            return inner_t, has_null
        return "dynamic", True

    s_type = schema_obj.get("type")
    if s_type == "integer":
        return "int", False
    if s_type == "number":
        return "double", False
    if s_type == "boolean":
        return "bool", False
    if s_type == "string":
        return "String", False
    if s_type == "array":
        items = schema_obj.get("items")
        inner_t, _ = _resolve_dart_type(
            items if isinstance(items, dict) else None, schemas_map, class_name_map
        )
        return f"List<{inner_t}>", False
    if s_type == "object":
        return "Map<String, dynamic>", False
    return "dynamic", True


def _dart_from_json_expr(
    raw_expr: str,
    dart_type: str,
    is_nullable: bool,
    class_name_map: dict[str, str],
) -> str:
    known_classes = set(class_name_map.values())
    if dart_type == "dynamic":
        return raw_expr
    if dart_type == "int":
        return (
            f"({raw_expr} as num?)?.toInt()"
            if is_nullable
            else f"({raw_expr} as num? ?? 0).toInt()"
        )
    if dart_type == "double":
        return (
            f"({raw_expr} as num?)?.toDouble()"
            if is_nullable
            else f"({raw_expr} as num? ?? 0).toDouble()"
        )
    if dart_type == "bool":
        return f"{raw_expr} as bool?" if is_nullable else f"({raw_expr} as bool? ?? false)"
    if dart_type == "String":
        return (
            f"{raw_expr}?.toString()" if is_nullable else f"({raw_expr}?.toString() ?? '')"
        )
    if dart_type == "Map<String, dynamic>":
        map_expr = f"({raw_expr} as Map?)?.cast<String, dynamic>()"
        return map_expr if is_nullable else f"({map_expr} ?? <String, dynamic>{{}})"
    if dart_type.startswith("List<") and dart_type.endswith(">"):
        inner = dart_type[5:-1]
        if inner in known_classes:
            item_map = f"{inner}.fromJson((e as Map).cast<String, dynamic>())"
        elif inner == "String":
            item_map = "e.toString()"
        elif inner == "int":
            item_map = "(e as num).toInt()"
        elif inner == "double":
            item_map = "(e as num).toDouble()"
        elif inner == "bool":
            item_map = "e as bool"
        elif inner == "Map<String, dynamic>":
            item_map = "(e as Map).cast<String, dynamic>()"
        else:
            item_map = "e"
        list_expr = f"({raw_expr} as List?)?.map((e) => {item_map}).toList()"
        return list_expr if is_nullable else f"({list_expr} ?? <{inner}>[])"
    if dart_type in known_classes:
        if is_nullable:
            return f"{raw_expr} is Map ? {dart_type}.fromJson(({raw_expr} as Map).cast<String, dynamic>()) : null"
        return f"{dart_type}.fromJson(({raw_expr} as Map? ?? const <String, dynamic>{{}}).cast<String, dynamic>())"
    return raw_expr


def _dart_to_json_expr(
    field_ident: str,
    dart_type: str,
    is_nullable: bool,
    class_name_map: dict[str, str],
) -> str:
    known_classes = set(class_name_map.values())
    if dart_type in known_classes:
        return f"{field_ident}?.toJson()" if is_nullable else f"{field_ident}.toJson()"
    if dart_type.startswith("List<") and dart_type.endswith(">"):
        inner = dart_type[5:-1]
        if inner in known_classes:
            return (
                f"{field_ident}?.map((e) => e.toJson()).toList()"
                if is_nullable
                else f"{field_ident}.map((e) => e.toJson()).toList()"
            )
    return field_ident


def _render_dart_client_files(spec: dict[str, Any], spec_sha256: str) -> dict[str, str]:
    schemas: dict[str, dict[str, Any]] = spec.get("components", {}).get("schemas", {})
    object_schemas = {
        name: obj
        for name, obj in sorted(schemas.items())
        if isinstance(obj, dict) and isinstance(obj.get("properties"), dict)
    }

    class_name_map: dict[str, str] = {}
    used_class_names: set[str] = set()
    for raw_name in object_schemas:
        cls_name = _to_pascal(raw_name)
        if cls_name in used_class_names:
            cls_name = f"{cls_name}{len(used_class_names)}"
        used_class_names.add(cls_name)
        class_name_map[raw_name] = cls_name

    # 1. openapi_meta.dart
    meta_code = "\n".join(
        [
            "// GENERATED CODE - DO NOT MODIFY BY HAND.",
            "// Regenerate with: make api-client (python backend/scripts/export_openapi.py --generate-dart-client)",
            "",
            f"const String kOpenApiSpecSha256 = '{spec_sha256}';",
            f"const int kOpenApiPathCount = {len(spec.get('paths', {}))};",
            "",
        ]
    )

    # 2. models.g.dart
    model_lines: list[str] = [
        "// GENERATED CODE - DO NOT MODIFY BY HAND.",
        "// ignore_for_file: lines_longer_than_80_chars, sort_constructors_first, avoid_dynamic_calls, inference_failure_on_collection_literal",
        "",
    ]
    for raw_name, obj in object_schemas.items():
        cls_name = class_name_map[raw_name]
        props: dict[str, Any] = obj.get("properties", {})
        req_set = set(obj.get("required") or [])

        fields: list[tuple[str, str, str, bool, bool]] = []
        used_idents: set[str] = set()
        for prop_key, prop_schema in props.items():
            ident = _to_camel(prop_key)
            if ident in used_idents:
                ident = f"{ident}{len(used_idents)}"
            used_idents.add(ident)
            d_type, type_nullable = _resolve_dart_type(
                prop_schema if isinstance(prop_schema, dict) else None,
                schemas,
                class_name_map,
            )
            is_req = prop_key in req_set and not type_nullable
            is_nullable = not is_req and d_type != "dynamic"
            fields.append((prop_key, ident, d_type, is_nullable, is_req))

        model_lines.append(f"class {cls_name} {{")
        if not fields:
            model_lines.append(f"  const {cls_name}();")
            model_lines.append(
                f"  factory {cls_name}.fromJson(Map<String, dynamic> json) => const {cls_name}();"
            )
            model_lines.append("  Map<String, dynamic> toJson() => <String, dynamic>{};")
            model_lines.append("}\n")
            continue

        ctor_params = ", ".join(
            f"{'required ' if is_req else ''}this.{ident}"
            for _, ident, _, _, is_req in fields
        )
        model_lines.append(f"  const {cls_name}({{{ctor_params}}});")
        model_lines.append("")
        model_lines.append(f"  factory {cls_name}.fromJson(Map<String, dynamic> json) => {cls_name}(")
        for prop_key, ident, d_type, is_nullable, _ in fields:
            escaped_key = prop_key.replace("'", "\\'")
            expr = _dart_from_json_expr(f"json['{escaped_key}']", d_type, is_nullable, class_name_map)
            model_lines.append(f"        {ident}: {expr},")
        model_lines.append("      );")
        model_lines.append("")

        for _, ident, d_type, is_nullable, _ in fields:
            suffix = "?" if is_nullable else ""
            model_lines.append(f"  final {d_type}{suffix} {ident};")
        model_lines.append("")
        model_lines.append("  Map<String, dynamic> toJson() => <String, dynamic>{")
        for prop_key, ident, d_type, is_nullable, _ in fields:
            escaped_key = prop_key.replace("'", "\\'")
            val_expr = _dart_to_json_expr(ident, d_type, is_nullable, class_name_map)
            if is_nullable:
                model_lines.append(f"        if ({ident} != null) '{escaped_key}': {val_expr},")
            else:
                model_lines.append(f"        '{escaped_key}': {val_expr},")
        model_lines.append("      };")
        model_lines.append("}\n")

    models_code = "\n".join(model_lines)

    # 3. sjb_api_client.g.dart
    client_lines: list[str] = [
        "// GENERATED CODE - DO NOT MODIFY BY HAND.",
        "// ignore_for_file: lines_longer_than_80_chars, sort_constructors_first, avoid_dynamic_calls, inference_failure_on_function_invocation, inference_failure_on_collection_literal, unused_import",
        "",
        "import 'package:dio/dio.dart';",
        "import 'package:api_client/src/generated/models.g.dart';",
        "export 'package:api_client/src/generated/models.g.dart';",
        "export 'package:api_client/src/generated/openapi_meta.dart';",
        "",
        "class SjbApiClient {",
        "  SjbApiClient(this._dio);",
        "",
        "  final Dio _dio;",
        "",
    ]

    used_methods: set[str] = set()
    for path, methods_map in sorted(spec.get("paths", {}).items()):
        if not isinstance(methods_map, dict):
            continue
        for http_method, op in sorted(methods_map.items()):
            if http_method.lower() not in {"get", "post", "put", "patch", "delete"}:
                continue
            if not isinstance(op, dict):
                continue

            op_id = str(op.get("operationId") or f"{http_method}_{path}")
            fn_name = _to_camel(op_id)
            if fn_name in used_methods:
                fn_name = f"{fn_name}{len(used_methods)}"
            used_methods.add(fn_name)

            params_spec = op.get("parameters") or []
            path_params: list[tuple[str, str, str]] = []
            query_params: list[tuple[str, str, str, bool]] = []
            has_idem_header = False

            for p in params_spec:
                if not isinstance(p, dict):
                    continue
                p_in = p.get("in")
                p_name = str(p.get("name") or "")
                p_ident = _to_camel(p_name)
                p_type, _ = _resolve_dart_type(
                    p.get("schema") if isinstance(p.get("schema"), dict) else None,
                    schemas,
                    class_name_map,
                )
                if p_type == "dynamic":
                    p_type = "String"
                p_req = bool(p.get("required", False))
                if p_in == "path":
                    path_params.append((p_name, p_ident, p_type))
                elif p_in == "query":
                    query_params.append((p_name, p_ident, p_type, p_req))
                elif p_in == "header" and p_name.lower() == "idempotency-key":
                    has_idem_header = True

            # Determine request body type if JSON body exists
            body_type: str | None = None
            body_req = False
            req_body = op.get("requestBody")
            if isinstance(req_body, dict):
                json_content = (req_body.get("content") or {}).get("application/json")
                if isinstance(json_content, dict):
                    b_schema = json_content.get("schema")
                    body_type, _ = _resolve_dart_type(
                        b_schema if isinstance(b_schema, dict) else None,
                        schemas,
                        class_name_map,
                    )
                    body_req = bool(req_body.get("required", True))

            # Determine 200/201 response type if JSON object
            resp_type = "dynamic"
            responses = op.get("responses") or {}
            ok_resp = responses.get("200") or responses.get("201")
            if isinstance(ok_resp, dict):
                ok_json = (ok_resp.get("content") or {}).get("application/json")
                if isinstance(ok_json, dict) and isinstance(ok_json.get("schema"), dict):
                    r_t, _ = _resolve_dart_type(
                        ok_json["schema"], schemas, class_name_map
                    )
                    resp_type = r_t

            # Build Dart method signature
            sig_params: list[str] = []
            used_param_idents: set[str] = set()
            for _raw_n, ident, dtype in path_params:
                if ident in used_param_idents:
                    ident = f"{ident}Path"
                used_param_idents.add(ident)
                sig_params.append(f"required {dtype} {ident}")

            if body_type is not None:
                b_ident = "body" if "body" not in used_param_idents else "requestBody"
                used_param_idents.add(b_ident)
                if body_req:
                    sig_params.append(f"required {body_type} {b_ident}")
                else:
                    sig_params.append(f"{body_type}? {b_ident}")

            dedup_query: list[tuple[str, str, str, bool]] = []
            for raw_n, ident, dtype, p_req in query_params:
                if ident in used_param_idents:
                    ident = f"{ident}Query"
                used_param_idents.add(ident)
                dedup_query.append((raw_n, ident, dtype, p_req))
                if p_req:
                    sig_params.append(f"required {dtype} {ident}")
                else:
                    sig_params.append(f"{dtype}? {ident}")

            if has_idem_header:
                sig_params.append("String? idempotencyKey")
            sig_params.append("CancelToken? cancelToken")

            params_block = "{" + ", ".join(sig_params) + "}"
            client_lines.append(f"  Future<{resp_type}> {fn_name}({params_block}) async {{")

            dart_path = path
            for raw_n, ident, _ in path_params:
                dart_path = dart_path.replace(f"{{{raw_n}}}", f"${{{ident}}}")
            client_lines.append(f"    final String path = '{dart_path}';")

            if dedup_query:
                client_lines.append("    final Map<String, dynamic> query = <String, dynamic>{")
                for raw_n, ident, _, p_req in dedup_query:
                    if p_req:
                        client_lines.append(f"      '{raw_n}': {ident},")
                    else:
                        client_lines.append(f"      if ({ident} != null) '{raw_n}': {ident},")
                client_lines.append("    };")

            data_expr = "null"
            if body_type is not None:
                b_ident = "body" if "body" in used_param_idents else "requestBody"
                if body_type in set(class_name_map.values()):
                    data_expr = f"{b_ident}?.toJson()" if not body_req else f"{b_ident}.toJson()"
                else:
                    data_expr = b_ident

            req_opts_parts = [f"method: '{http_method.upper()}'"]
            if has_idem_header:
                req_opts_parts.append(
                    "headers: idempotencyKey != null ? <String, dynamic>{'Idempotency-Key': idempotencyKey} : null"
                )
            opts_str = f"Options({', '.join(req_opts_parts)})"

            client_lines.append("    final Response<dynamic> response = await _dio.request<dynamic>(")
            client_lines.append("      path,")
            if data_expr != "null":
                client_lines.append(f"      data: {data_expr},")
            if dedup_query:
                client_lines.append("      queryParameters: query,")
            client_lines.append(f"      options: {opts_str},")
            client_lines.append("      cancelToken: cancelToken,")
            client_lines.append("    );")

            known_classes = set(class_name_map.values())
            if resp_type in known_classes:
                client_lines.append(
                    f"    return {resp_type}.fromJson((response.data as Map).cast<String, dynamic>());"
                )
            elif resp_type == "Map<String, dynamic>":
                client_lines.append(
                    "    return (response.data as Map? ?? const <String, dynamic>{}).cast<String, dynamic>();"
                )
            elif resp_type.startswith("List<") and resp_type.endswith(">"):
                inner = resp_type[5:-1]
                if inner in known_classes:
                    client_lines.append(
                        f"    return (response.data as List? ?? const <dynamic>[]).map((dynamic e) => {inner}.fromJson((e as Map).cast<String, dynamic>())).toList();"
                    )
                else:
                    client_lines.append(
                        f"    return (response.data as List? ?? const <dynamic>[]).cast<{inner}>();"
                    )
            elif resp_type == "String":
                client_lines.append("    return response.data?.toString() ?? '';")
            elif resp_type == "bool":
                client_lines.append("    return (response.data as bool?) ?? false;")
            elif resp_type == "int":
                client_lines.append("    return (response.data as num? ?? 0).toInt();")
            elif resp_type == "double":
                client_lines.append("    return (response.data as num? ?? 0).toDouble();")
            else:
                client_lines.append("    return response.data;")
            client_lines.append("  }\n")

    client_lines.append("}\n")
    client_code = "\n".join(client_lines)

    return {
        "openapi_meta.dart": meta_code,
        "models.g.dart": models_code,
        "sjb_api_client.g.dart": client_code,
    }


def generate_dart_client(
    openapi_path: Path | None = None,
    output_dir: Path | None = None,
) -> Path:
    spec_path = openapi_path or _default_output_path()
    raw_bytes = spec_path.read_bytes()
    spec_sha256 = hashlib.sha256(raw_bytes).hexdigest()
    spec = json.loads(raw_bytes.decode("utf-8"))

    target_dir = output_dir or _default_dart_out_dir()
    target_dir.mkdir(parents=True, exist_ok=True)
    files = _render_dart_client_files(spec, spec_sha256)
    for fname, content in files.items():
        (target_dir / fname).write_text(content, encoding="utf-8")
    return target_dir


def check_dart_client(
    openapi_path: Path | None = None,
    output_dir: Path | None = None,
) -> bool:
    spec_path = openapi_path or _default_output_path()
    if not spec_path.exists():
        return False
    raw_bytes = spec_path.read_bytes()
    spec_sha256 = hashlib.sha256(raw_bytes).hexdigest()
    spec = json.loads(raw_bytes.decode("utf-8"))

    target_dir = output_dir or _default_dart_out_dir()
    files = _render_dart_client_files(spec, spec_sha256)
    for fname, expected in files.items():
        fpath = target_dir / fname
        if not fpath.exists() or fpath.read_text(encoding="utf-8") != expected:
            return False
    return True


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Export SJB Venue Hub OpenAPI schema and Dart client.")
    parser.add_argument("--output", type=Path, default=None, help="Output OpenAPI JSON path")
    parser.add_argument("--stdout", action="store_true", help="Print schema to stdout instead")
    parser.add_argument(
        "--check",
        action="store_true",
        help="Fail with non-zero exit code if committed openapi.json is stale.",
    )
    parser.add_argument(
        "--strict-app",
        action="store_true",
        help="Export strictly from create_app() without discovering unmounted module routers.",
    )
    parser.add_argument(
        "--generate-dart-client",
        action="store_true",
        help="Generate typed Dart Dio models and client into packages/api_client/lib/src/generated/.",
    )
    parser.add_argument(
        "--check-dart-client",
        action="store_true",
        help="Fail with non-zero exit code if generated Dart client is stale relative to openapi.json.",
    )
    parser.add_argument("--dart-out", type=Path, default=None, help="Dart generated output dir")
    args = parser.parse_args()
    include_unmounted = not args.strict_app

    if args.generate_dart_client:
        out_dir = generate_dart_client(args.output, args.dart_out)
        print(f"Generated Dart API client in {out_dir}")
    elif args.check_dart_client:
        if not check_dart_client(args.output, args.dart_out):
            print("Generated Dart API client is stale; regenerate from openapi.json.", file=sys.stderr)
            sys.exit(1)
        print("Generated Dart API client is up to date.")
    elif args.stdout:
        print(
            json.dumps(
                build_openapi_schema(include_unmounted_modules=include_unmounted),
                indent=2,
            )
        )
    elif args.check:
        if not check_openapi_schema(
            args.output, include_unmounted_modules=include_unmounted
        ):
            print("OpenAPI schema is stale; run scripts/export_openapi.py.", file=sys.stderr)
            sys.exit(1)
        print("OpenAPI schema is up to date.")
    else:
        written = export_openapi_schema(
            args.output, include_unmounted_modules=include_unmounted
        )
        print(f"Exported OpenAPI schema to {written}")
