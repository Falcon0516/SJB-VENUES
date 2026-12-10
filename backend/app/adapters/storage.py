"""Object storage adapter: MinIO / S3 presigned PUT and signed GET."""

import asyncio
from abc import ABC, abstractmethod
from dataclasses import dataclass, field
from typing import Any

import boto3
from botocore.client import Config as BotoConfig

from app.core.config import Settings
from app.core.enums import StorageProviderType


@dataclass(slots=True)
class PresignedUpload:
    upload_url: str
    storage_key: str
    bucket: str
    public_url: str | None
    headers: dict[str, str] = field(default_factory=dict)
    expires_in: int = 900


class StorageAdapter(ABC):
    @abstractmethod
    async def presign_put(
        self,
        *,
        bucket: str,
        key: str,
        content_type: str,
        expires_in: int = 900,
    ) -> PresignedUpload: ...

    @abstractmethod
    async def presign_get(self, *, bucket: str, key: str, expires_in: int = 300) -> str: ...

    @abstractmethod
    async def put_bytes(
        self, *, bucket: str, key: str, data: bytes, content_type: str
    ) -> str: ...

    @abstractmethod
    async def get_bytes(self, *, bucket: str, key: str) -> bytes: ...

    @abstractmethod
    async def head_object(self, *, bucket: str, key: str) -> dict[str, Any]: ...

    @abstractmethod
    async def delete_object(self, *, bucket: str, key: str) -> None: ...

    @abstractmethod
    def build_public_url(self, key: str) -> str: ...

    @abstractmethod
    async def ping(self) -> bool: ...


class S3StorageAdapter(StorageAdapter):
    """MinIO and AWS S3 compatible object storage adapter."""

    def __init__(self, settings: Settings) -> None:
        self.settings = settings
        boto_cfg = BotoConfig(signature_version="s3v4", s3={"addressing_style": "path"})
        self._internal_client = boto3.client(
            "s3",
            endpoint_url=settings.s3_endpoint or None,
            aws_access_key_id=settings.s3_access_key,
            aws_secret_access_key=settings.s3_secret_key,
            region_name=settings.s3_region,
            config=boto_cfg,
        )
        # Separate presigner pointing at public endpoint so SigV4 Host header matches browser/app
        public_ep = settings.s3_public_endpoint or settings.s3_endpoint or None
        self._presign_client = boto3.client(
            "s3",
            endpoint_url=public_ep,
            aws_access_key_id=settings.s3_access_key,
            aws_secret_access_key=settings.s3_secret_key,
            region_name=settings.s3_region,
            config=boto_cfg,
        )

    def build_public_url(self, key: str) -> str:
        base = self.settings.cdn_base_url.rstrip("/")
        clean_key = key.lstrip("/")
        return f"{base}/{clean_key}"

    async def presign_put(
        self,
        *,
        bucket: str,
        key: str,
        content_type: str,
        expires_in: int = 900,
    ) -> PresignedUpload:
        url = await asyncio.to_thread(
            self._presign_client.generate_presigned_url,
            "put_object",
            Params={"Bucket": bucket, "Key": key, "ContentType": content_type},
            ExpiresIn=expires_in,
        )
        public_url = (
            self.build_public_url(key) if bucket == self.settings.s3_bucket else None
        )
        return PresignedUpload(
            upload_url=str(url),
            storage_key=key,
            bucket=bucket,
            public_url=public_url,
            headers={"Content-Type": content_type},
            expires_in=expires_in,
        )

    async def presign_get(self, *, bucket: str, key: str, expires_in: int = 300) -> str:
        url = await asyncio.to_thread(
            self._presign_client.generate_presigned_url,
            "get_object",
            Params={"Bucket": bucket, "Key": key},
            ExpiresIn=expires_in,
        )
        return str(url)

    async def put_bytes(
        self, *, bucket: str, key: str, data: bytes, content_type: str
    ) -> str:
        await asyncio.to_thread(
            self._internal_client.put_object,
            Bucket=bucket,
            Key=key,
            Body=data,
            ContentType=content_type,
        )
        if bucket == self.settings.s3_bucket:
            return self.build_public_url(key)
        return key

    async def get_bytes(self, *, bucket: str, key: str) -> bytes:
        resp = await asyncio.to_thread(
            self._internal_client.get_object, Bucket=bucket, Key=key
        )
        body = resp["Body"]
        return bytes(await asyncio.to_thread(body.read))

    async def head_object(self, *, bucket: str, key: str) -> dict[str, Any]:
        resp = await asyncio.to_thread(
            self._internal_client.head_object, Bucket=bucket, Key=key
        )
        return dict(resp)

    async def delete_object(self, *, bucket: str, key: str) -> None:
        await asyncio.to_thread(self._internal_client.delete_object, Bucket=bucket, Key=key)

    async def ping(self) -> bool:
        try:
            await asyncio.to_thread(self._internal_client.head_bucket, Bucket=self.settings.s3_bucket)
            return True
        except Exception:
            return False


def build_storage_adapter(settings: Settings) -> StorageAdapter:
    if settings.storage_provider in {
        StorageProviderType.MINIO,
        StorageProviderType.S3,
        StorageProviderType.CLOUDINARY,
    }:
        return S3StorageAdapter(settings)
    return S3StorageAdapter(settings)
