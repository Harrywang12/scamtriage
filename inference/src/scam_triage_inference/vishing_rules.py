from __future__ import annotations

import re
from abc import ABC, abstractmethod
from collections.abc import Sequence
from dataclasses import dataclass

from .models import TimestampedEvidence, TranscriptSegment, VishingCategory


@dataclass(frozen=True)
class TranscriptWindow:
    segments: Sequence[TranscriptSegment]
    segment_indices: Sequence[int]


class VishingRule(ABC):
    """One readable, deterministic Stage 1 vishing category."""

    category: VishingCategory

    @abstractmethod
    def evaluate(self, window: TranscriptWindow) -> list[TimestampedEvidence]:
        raise NotImplementedError


class _RegexVishingRule(VishingRule):
    patterns: tuple[re.Pattern[str], ...]

    def evaluate(self, window: TranscriptWindow) -> list[TimestampedEvidence]:
        evidence: list[TimestampedEvidence] = []
        for segment, segment_index in zip(
            window.segments,
            window.segment_indices,
            strict=True,
        ):
            for pattern in self.patterns:
                match = pattern.search(segment.text)
                if match is None:
                    continue
                evidence.append(
                    TimestampedEvidence(
                        category=self.category,
                        quote=match.group(0),
                        start_seconds=segment.start_seconds,
                        end_seconds=segment.end_seconds,
                        segment_start_index=segment_index,
                        segment_end_index=segment_index,
                    )
                )
                break
        return evidence


def _patterns(*values: str) -> tuple[re.Pattern[str], ...]:
    return tuple(re.compile(value, re.IGNORECASE) for value in values)


class ImpersonationRule(_RegexVishingRule):
    category = VishingCategory.IMPERSONATION
    patterns = _patterns(
        r"\b(?:CRA|Canada Revenue Agency|IRCC|Immigration,? Refugees and Citizenship Canada|"
        r"immigration|CBSA|police|RCMP)\b",
        r"\b(?:your|the) bank\b|\b(?:bank|fraud|security) department\b",
        r"\b(?:technical|tech|Microsoft|Apple|computer) support\b",
        r"\b(?:your )?(?:son|daughter|grandson|granddaughter|nephew|niece|family member)\b",
    )


class ThreatRule(_RegexVishingRule):
    category = VishingCategory.THREAT
    patterns = _patterns(
        r"\b(?:arrest(?:ed)?|warrant|deport(?:ed|ation)?|legal action|criminal charges?)\b",
        r"\b(?:account|benefits?|SIN|visa|status) (?:will be |is )?"
        r"(?:closed|frozen|suspended|cancelled|revoked)\b",
    )


class UrgencyRule(_RegexVishingRule):
    category = VishingCategory.URGENCY
    patterns = _patterns(
        r"\b(?:immediately|right now|act now|today|final chance|last chance|urgent(?:ly)?)\b",
        r"\bwithin (?:the next )?(?:\d+|one|two) (?:minutes?|hours?)\b",
        r"\b(?:stay|remain) on the line\b",
    )


class PaymentRule(_RegexVishingRule):
    category = VishingCategory.PAYMENT
    patterns = _patterns(
        r"\b(?:gift cards?|bitcoin|cryptocurrency|crypto|wire transfer|e-?transfer|"
        r"Interac|money transfer)\b",
        r"\b(?:pay|send|transfer) (?:the |a |your )?(?:fee|fine|money|funds?|payment|dollars?)\b",
        r"\b(?:pay|send|transfer) \$?\d[\d,.]*\b",
    )


class SecrecyRule(_RegexVishingRule):
    category = VishingCategory.SECRECY
    patterns = _patterns(
        r"\b(?:do not|don't) tell (?:your )?(?:family|bank|police|lawyer|anyone)\b",
        r"\bkeep (?:this|it) (?:a )?secret\b",
        r"\bbetween (?:you and me|us)\b",
    )


class CredentialRule(_RegexVishingRule):
    category = VishingCategory.CREDENTIAL
    patterns = _patterns(
        r"\b(?<!never )(?<!not )(?<!don't )(?:tell|give|send|share|provide|read) "
        r"(?:me |us )?(?:your |the )?"
        r"(?:one[ -]time (?:code|password)|verification code|OTP|PIN|password|SIN|"
        r"social insurance number|passport number)\b",
        r"\bwhat is (?:your |the )?(?:one[ -]time (?:code|password)|verification code|"
        r"OTP|PIN|password|SIN)\b",
    )


class RemoteAccessRule(_RegexVishingRule):
    category = VishingCategory.REMOTE_ACCESS
    patterns = _patterns(
        r"\b(?:install|download|open) (?:AnyDesk|TeamViewer|remote (?:access|support) software)\b",
        r"\b(?:allow|give|grant|enable) (?:me |us )?"
        r"(?:remote access|device control|screen control)\b",
        r"\bshare your screen\b",
    )


class CallbackAvoidanceRule(_RegexVishingRule):
    category = VishingCategory.CALLBACK_AVOIDANCE
    patterns = _patterns(
        r"\b(?:do not|don't) (?:hang up|call back|call the official number|contact the bank|"
        r"contact the government|verify this)\b",
        r"\b(?:you cannot|can't) call (?:us |them )?back\b",
        r"\b(?:stay|remain) on the line and (?:do not|don't) call\b",
    )


DEFAULT_VISHING_RULES: tuple[VishingRule, ...] = (
    ImpersonationRule(),
    ThreatRule(),
    UrgencyRule(),
    PaymentRule(),
    SecrecyRule(),
    CredentialRule(),
    RemoteAccessRule(),
    CallbackAvoidanceRule(),
)
