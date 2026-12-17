"""Compatibility re-export shim for openclaw-skill/skill.py (single source of truth)."""

from __future__ import annotations

import importlib.util
from pathlib import Path

_CANONICAL_PATH = Path(__file__).resolve().parent.parent / "openclaw-skill" / "skill.py"
_SPEC = importlib.util.spec_from_file_location("_openclaw_skill_canonical", _CANONICAL_PATH)
if _SPEC is None or _SPEC.loader is None:  # pragma: no cover
    raise ImportError(f"Cannot load canonical OpenClaw skill from {_CANONICAL_PATH}")
_MOD = importlib.util.module_from_spec(_SPEC)
_SPEC.loader.exec_module(_MOD)

SiguiSecuritySkill = _MOD.SiguiSecuritySkill
get_skill_manifest = _MOD.get_skill_manifest

__all__ = ["SiguiSecuritySkill", "get_skill_manifest"]
