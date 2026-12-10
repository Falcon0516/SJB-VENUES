"""Strict Pydantic v2 discriminated-union schemas for dynamic form definitions."""

import uuid
from datetime import datetime
from typing import Annotated, Any, Literal

from pydantic import BaseModel, Field, model_validator

from app.core.enums import FormKey
from app.core.publishing import FieldDiff


class FormFieldOption(BaseModel):
    value: str = Field(min_length=1, max_length=120)
    label: str = Field(min_length=1, max_length=200)
    icon: str | None = Field(default=None, max_length=100)


class VisibleIfCondition(BaseModel):
    field: str = Field(min_length=1, max_length=100)
    op: Literal["eq", "neq", "in", "truthy"] = "eq"
    value: Any = None


class _BaseFormField(BaseModel):
    key: str = Field(min_length=1, max_length=100, pattern=r"^[a-z][a-z0-9_]*$")
    label: str = Field(min_length=1, max_length=200)
    help: str | None = Field(default=None, max_length=500)
    required: bool = False
    order: int = Field(default=0, ge=0)
    section: str = Field(default="general", min_length=1, max_length=100)
    visible_if: VisibleIfCondition | None = None
    maps_to: str | None = Field(default=None, max_length=120)


class NumberFormField(_BaseFormField):
    type: Literal["number"] = "number"
    min: float | None = None
    max: float | None = None
    step: float | None = Field(default=None, gt=0)
    unit: str | None = Field(default=None, max_length=40)
    default: float | None = None

    @model_validator(mode="after")
    def validate_bounds(self) -> "NumberFormField":
        if self.min is not None and self.max is not None and self.max < self.min:
            raise ValueError("max must be >= min.")
        return self


class SliderFormField(_BaseFormField):
    type: Literal["slider"] = "slider"
    min: float = 0
    max: float = 100
    step: float = Field(default=1, gt=0)
    unit: str | None = Field(default=None, max_length=40)
    default: float | None = None

    @model_validator(mode="after")
    def validate_bounds(self) -> "SliderFormField":
        if self.max < self.min:
            raise ValueError("slider max must be >= min.")
        return self


class _ChoiceFormField(_BaseFormField):
    options: list[FormFieldOption] = Field(min_length=1)

    @model_validator(mode="after")
    def validate_unique_options(self) -> "_ChoiceFormField":
        vals = [o.value for o in self.options]
        if len(set(vals)) != len(vals):
            raise ValueError("Option values within a field must be unique.")
        return self


class SingleChoiceFormField(_ChoiceFormField):
    type: Literal["single_choice"] = "single_choice"
    default: str | None = None


class MultiChoiceFormField(_ChoiceFormField):
    type: Literal["multi_choice"] = "multi_choice"
    default: list[str] = Field(default_factory=list)


class ChipsFormField(_ChoiceFormField):
    type: Literal["chips"] = "chips"
    multi: bool = True
    default: list[str] = Field(default_factory=list)


class DropdownFormField(_ChoiceFormField):
    type: Literal["dropdown"] = "dropdown"
    default: str | None = None


class ToggleFormField(_BaseFormField):
    type: Literal["toggle"] = "toggle"
    default: bool = False


class TextFormField(_BaseFormField):
    type: Literal["text"] = "text"
    placeholder: str | None = Field(default=None, max_length=200)
    min_length: int | None = Field(default=None, ge=0)
    max_length: int | None = Field(default=None, ge=1)
    default: str | None = None

    @model_validator(mode="after")
    def validate_lengths(self) -> "TextFormField":
        if (
            self.min_length is not None
            and self.max_length is not None
            and self.max_length < self.min_length
        ):
            raise ValueError("max_length must be >= min_length.")
        return self


class LongTextFormField(_BaseFormField):
    type: Literal["long_text"] = "long_text"
    placeholder: str | None = Field(default=None, max_length=300)
    min_length: int | None = Field(default=None, ge=0)
    max_length: int | None = Field(default=None, ge=1)
    default: str | None = None

    @model_validator(mode="after")
    def validate_lengths(self) -> "LongTextFormField":
        if (
            self.min_length is not None
            and self.max_length is not None
            and self.max_length < self.min_length
        ):
            raise ValueError("max_length must be >= min_length.")
        return self


class ImageUploadFormField(_BaseFormField):
    type: Literal["image_upload"] = "image_upload"
    max_files: int = Field(default=1, ge=1, le=10)
    accepted_mime: list[str] = Field(
        default_factory=lambda: ["image/jpeg", "image/png", "image/webp"]
    )


class UrlFormField(_BaseFormField):
    type: Literal["url"] = "url"
    placeholder: str | None = Field(default=None, max_length=200)
    default: str | None = None


FormFieldSchema = Annotated[
    NumberFormField
    | SliderFormField
    | SingleChoiceFormField
    | MultiChoiceFormField
    | ChipsFormField
    | DropdownFormField
    | ToggleFormField
    | TextFormField
    | LongTextFormField
    | ImageUploadFormField
    | UrlFormField,
    Field(discriminator="type"),
]


class FormSectionSchema(BaseModel):
    key: str = Field(min_length=1, max_length=100)
    title: str = Field(min_length=1, max_length=200)
    description: str | None = Field(default=None, max_length=500)
    order: int = Field(default=0, ge=0)


class FormSchemaDocument(BaseModel):
    title: str = Field(min_length=1, max_length=200)
    description: str | None = Field(default=None, max_length=1000)
    sections: list[FormSectionSchema] = Field(default_factory=list)
    fields: list[FormFieldSchema] = Field(min_length=1)

    @model_validator(mode="after")
    def validate_unique_field_keys(self) -> "FormSchemaDocument":
        keys = [f.key for f in self.fields]
        if len(set(keys)) != len(keys):
            raise ValueError("Field keys within a form definition must be unique.")
        return self


class FormDraftRequest(BaseModel):
    schema_doc: FormSchemaDocument = Field(alias="schema")


class FormPublishRequest(BaseModel):
    confirmation_token: str = Field(min_length=16, max_length=256)
    change_note: str | None = Field(default=None, max_length=500)


class FormDefinitionRead(BaseModel):
    key: FormKey
    version: int
    status: str
    form_schema: dict[str, Any] = Field(alias="schema")
    published_at: datetime | None = None

    model_config = {"populate_by_name": True}


class FormPreviewResponse(BaseModel):
    key: FormKey
    published_version: int
    has_pending_draft: bool
    preview: FormDefinitionRead
    diff_summary: list[FieldDiff]
    confirmation_token: str


class FormVersionItem(BaseModel):
    version: int
    status: str
    change_note: str | None = None
    created_by: uuid.UUID | None = None
    created_at: datetime
    form_schema: dict[str, Any] = Field(alias="schema")

    model_config = {"populate_by_name": True}
