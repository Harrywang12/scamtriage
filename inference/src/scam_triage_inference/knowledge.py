from __future__ import annotations

import re
from dataclasses import dataclass
from datetime import date
from pathlib import Path
from urllib.parse import urlparse

from pydantic import BaseModel, ConfigDict, Field, field_validator, model_validator

from .models import InputEvent

SUPPORTED_LANGUAGES = ("en", "fr", "zh-Hans", "ar", "pa")
PACK_FILENAME = "knowledge-pack.json"
DOMAIN_PATTERN = re.compile(r"^[a-z0-9.-]+$")


class KnowledgeRecord(BaseModel):
    model_config = ConfigDict(extra="forbid", strict=True)

    id: str = Field(pattern=r"^[a-z0-9][a-z0-9_-]{2,63}$")
    source_agency: str = Field(min_length=2, max_length=160)
    topic: str = Field(min_length=2, max_length=80)
    language: str = Field(min_length=2, max_length=16)
    summary: str = Field(min_length=20, max_length=800)
    source_url: str
    source_date: date
    review_date: date
    knowledge_pack_version: str = Field(pattern=r"^\d+\.\d+\.\d+$")
    keywords: list[str] = Field(min_length=1, max_length=32)
    gate_categories: list[str] = Field(min_length=1, max_length=12)
    trusted_domains: list[str] = Field(min_length=1, max_length=12)
    safe_action_templates: dict[str, str]

    @field_validator("source_url")
    @classmethod
    def source_must_be_official_https(cls, value: str) -> str:
        parsed = urlparse(value)
        hostname = (parsed.hostname or "").lower()
        if parsed.scheme != "https" or not hostname:
            raise ValueError("source_url must be an absolute HTTPS URL")
        if not (
            hostname == "canada.ca"
            or hostname.endswith(".canada.ca")
            or hostname == "antifraudcentre-centreantifraude.ca"
            or hostname.endswith(".antifraudcentre-centreantifraude.ca")
        ):
            raise ValueError("source_url must use an approved official Canadian domain")
        return value

    @field_validator("trusted_domains")
    @classmethod
    def domains_are_normalized(cls, values: list[str]) -> list[str]:
        if len(values) != len(set(values)):
            raise ValueError("trusted_domains must be unique")
        if any(value != value.lower() or not DOMAIN_PATTERN.fullmatch(value) for value in values):
            raise ValueError("trusted_domains must be normalized hostnames")
        return values

    @field_validator("keywords", "gate_categories")
    @classmethod
    def string_lists_are_unique(cls, values: list[str]) -> list[str]:
        if len(values) != len(set(values)) or any(not value.strip() for value in values):
            raise ValueError("list entries must be non-empty and unique")
        return values

    @field_validator("safe_action_templates")
    @classmethod
    def all_supported_actions_are_present(cls, values: dict[str, str]) -> dict[str, str]:
        if set(values) != set(SUPPORTED_LANGUAGES):
            raise ValueError("safe_action_templates must contain every supported language")
        if any(not value.strip() or len(value) > 500 for value in values.values()):
            raise ValueError("safe action templates must be non-empty and bounded")
        return values


class KnowledgePackDocument(BaseModel):
    model_config = ConfigDict(extra="forbid", strict=True)

    version: str = Field(pattern=r"^\d+\.\d+\.\d+$")
    published_at: date
    review_status: str = Field(pattern=r"^official_sources_verified$")
    records: list[KnowledgeRecord] = Field(min_length=1, max_length=128)

    @model_validator(mode="after")
    def records_match_pack(self) -> KnowledgePackDocument:
        if len({record.id for record in self.records}) != len(self.records):
            raise ValueError("knowledge record ids must be unique")
        if any(record.knowledge_pack_version != self.version for record in self.records):
            raise ValueError("knowledge record version does not match the pack")
        if any(record.review_date > self.published_at for record in self.records):
            raise ValueError("record review date cannot follow pack publication")
        return self


@dataclass(frozen=True, slots=True)
class KnowledgePack:
    document: KnowledgePackDocument
    source_path: Path

    @classmethod
    def load(cls, path: Path) -> KnowledgePack:
        source = path / PACK_FILENAME if path.is_dir() else path
        if not source.is_file():
            raise FileNotFoundError(f"knowledge pack is missing: {source}")
        try:
            raw = source.read_bytes()
        except OSError as error:
            raise ValueError(f"knowledge pack is unreadable: {source}") from error
        return cls(
            document=KnowledgePackDocument.model_validate_json(raw),
            source_path=source,
        )

    def context_for(self, event: InputEvent, *, limit: int = 3) -> list[dict[str, object]]:
        if limit <= 0:
            return []
        normalized_text = event.normalized_text.casefold()
        event_categories = set(event.metadata.categories_from_gate)
        event_host = (urlparse(str(event.url)).hostname or "").lower() if event.url else ""
        language = event.language if event.language in SUPPORTED_LANGUAGES else "en"

        ranked: list[tuple[int, str, KnowledgeRecord]] = []
        for record in self.document.records:
            score = 0
            score += 4 * len(event_categories.intersection(record.gate_categories))
            score += 2 * sum(keyword.casefold() in normalized_text for keyword in record.keywords)
            if event_host and any(
                event_host == domain or event_host.endswith(f".{domain}")
                for domain in record.trusted_domains
            ):
                score += 3
            if score:
                ranked.append((score, record.id, record))

        ranked.sort(key=lambda item: (-item[0], item[1]))
        return [
            {
                "id": record.id,
                "source_agency": record.source_agency,
                "topic": record.topic,
                "summary": record.summary,
                "trusted_domains": record.trusted_domains,
                "safe_action": record.safe_action_templates[language],
                "source_date": record.source_date.isoformat(),
                "review_date": record.review_date.isoformat(),
                "knowledge_pack_version": record.knowledge_pack_version,
            }
            for _score, _identifier, record in ranked[:limit]
        ]
