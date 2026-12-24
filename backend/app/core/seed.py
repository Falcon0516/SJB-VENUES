"""Idempotent minimal foundation seed (RBAC, settings, approval policies, accounts)."""

import asyncio
import base64
import copy
import hashlib
from typing import Any

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.database import get_engine, get_session_factory
from app.core.enums import (
    ApprovalPolicyMode,
    AuthProvider,
    EscalationField,
    EscalationMatchMode,
    EscalationOperator,
    RenterType,
    StaffRoleName,
    UserRoleType,
    VersionedDocStatus,
)
from app.core.logging import configure_logging, get_logger
from app.core.models.auth import Profile, StaffTotp, User
from app.core.models.payments import InvoiceCounter, InvoiceTemplate
from app.core.models.rbac import Permission, RolePermission, StaffRole, UserRole
from app.core.models.system import Setting, SettingVersion
from app.core.models.venues import ApprovalPolicy, EscalationRule
from app.core.security import encrypt_secret, hash_password
from app.core.time import financial_year_label, utc_now
from app.modules.rbac.constants import DEFAULT_ROLE_DEFINITIONS, PERMISSION_DESCRIPTIONS
from app.modules.settings.registry import SETTINGS_REGISTRY

logger = get_logger("app.core.seed")

# Deterministic base32 dev TOTP secrets so staff accounts work with pyotp OR dev bypass 000000
DEV_STAFF_ACCOUNTS: list[tuple[str, str, StaffRoleName, str]] = [
    ("super@sjbit.edu.in", "Super Admin (SJBIT)", StaffRoleName.SUPER_ADMIN, "SjbSuper@2026!"),
    ("principal@sjbit.edu.in", "Dr. Mahendra Prashanth", StaffRoleName.PRINCIPAL, "SjbPrincipal@2026!"),
    ("finance@sjbit.edu.in", "Finance Office (SJBIT)", StaffRoleName.FINANCE, "SjbFinance@2026!"),
]

DEV_RENTER_ACCOUNTS: list[tuple[str, str, str, RenterType, str, str, str]] = [
    (
        "renter.org@example.com",
        "+919900000001",
        "Arjun Mehta",
        RenterType.EXTERNAL_ORGANISATION,
        "SjbRenter@2026!",
        "SJBIT IEEE Student Branch",
        "Chair, Student Chapter",
    ),
    (
        "renter.person@example.com",
        "+919900000002",
        "Ananya Rao",
        RenterType.EXTERNAL_INDIVIDUAL,
        "SjbRenter@2026!",
        "Kengeri Fine Arts Collective",
        "Event Curator",
    ),
    (
        "renter.cse@example.com",
        "+919900000003",
        "Dr. Kavitha Shetty",
        RenterType.EXTERNAL_ORGANISATION,
        "SjbRenter@2026!",
        "CSE Research & Dev Forum",
        "Faculty Convener",
    ),
    (
        "renter.sports@example.com",
        "+919900000004",
        "Vikram Hegde",
        RenterType.EXTERNAL_ORGANISATION,
        "SjbRenter@2026!",
        "Bengaluru District Sports Academy",
        "Tournament Director",
    ),
    (
        "renter.club@example.com",
        "+919900000005",
        "Meera Kulkarni",
        RenterType.EXTERNAL_ORGANISATION,
        "SjbRenter@2026!",
        "Rotary Club of Kengeri",
        "Programme Convenor",
    ),
]


def deterministic_dev_totp_secret(email: str) -> str:
    digest = hashlib.sha256(f"sjbit-dev-totp:{email}".encode()).digest()[:20]
    return base64.b32encode(digest).decode("ascii")


async def seed_rbac(db: AsyncSession) -> dict[str, StaffRole]:
    perm_map: dict[str, Permission] = {}
    existing_perms = {
        p.code: p for p in (await db.execute(select(Permission))).scalars().all()
    }
    for code, (module, desc) in PERMISSION_DESCRIPTIONS.items():
        perm = existing_perms.get(code.value)
        if perm is None:
            perm = Permission(code=code.value, module=module, description=desc)
            db.add(perm)
        else:
            perm.module = module
            perm.description = desc
        perm_map[code.value] = perm
    await db.flush()

    existing_roles = {
        r.name: r for r in (await db.execute(select(StaffRole))).scalars().all()
    }
    role_map: dict[str, StaffRole] = {}
    for role_enum, (display_name, desc, default_perm_codes) in DEFAULT_ROLE_DEFINITIONS.items():
        role = existing_roles.get(role_enum.value)
        is_new_role = role is None
        if role is None:
            role = StaffRole(
                name=role_enum.value,
                display_name=display_name,
                description=desc,
                is_system=True,
            )
            db.add(role)
            await db.flush()
        role_map[role_enum.value] = role

        if is_new_role:
            for p_code in default_perm_codes:
                db.add(RolePermission(role_id=role.id, permission_id=perm_map[p_code].id))
    await db.flush()
    return role_map


async def seed_approval_policies(db: AsyncSession) -> ApprovalPolicy:
    existing = {
        p.name: p for p in (await db.execute(select(ApprovalPolicy))).scalars().all()
    }
    policies_spec: list[dict[str, Any]] = [
        {
            "name": "Standard (either can approve)",
            "description": "Either College Administration or the Principal can approve or reject. First valid decision wins.",
            "mode": ApprovalPolicyMode.ANY_ONE.value,
            "steps": [
                {"order": 1, "role": StaffRoleName.ADMINISTRATION.value},
                {"order": 1, "role": StaffRoleName.PRINCIPAL.value},
            ],
            "reject_by_any": True,
            "sla_hours": 48,
            "auto_expire_hours": 120,
            "payment_deadline_hours": 24,
            "is_default": True,
            "is_active": True,
        },
        {
            "name": "Administration then Principal",
            "description": "College Administration completes initial review before forwarding to the Principal for final approval.",
            "mode": ApprovalPolicyMode.SEQUENTIAL.value,
            "steps": [
                {"order": 1, "role": StaffRoleName.ADMINISTRATION.value},
                {"order": 2, "role": StaffRoleName.PRINCIPAL.value},
            ],
            "reject_by_any": True,
            "sla_hours": 48,
            "auto_expire_hours": 120,
            "payment_deadline_hours": 24,
            "is_default": False,
            "is_active": True,
        },
        {
            "name": "Principal only",
            "description": "Routed directly to the Principal for approval.",
            "mode": ApprovalPolicyMode.SEQUENTIAL.value,
            "steps": [
                {"order": 1, "role": StaffRoleName.PRINCIPAL.value},
            ],
            "reject_by_any": True,
            "sla_hours": 48,
            "auto_expire_hours": 120,
            "payment_deadline_hours": 24,
            "is_default": False,
            "is_active": True,
        },
    ]

    standard_policy: ApprovalPolicy | None = existing.get("Standard (either can approve)")
    for spec in policies_spec:
        if spec["name"] not in existing:
            policy = ApprovalPolicy(**spec)
            db.add(policy)
            await db.flush()
            if spec["is_default"]:
                standard_policy = policy
    assert standard_policy is not None
    return standard_policy


async def seed_escalation_rules(db: AsyncSession) -> None:
    existing_names = {
        r.name for r in (await db.execute(select(EscalationRule))).scalars().all()
    }
    defaults: list[dict[str, Any]] = [
        {
            "name": "Main Auditorium always needs Principal",
            "match": EscalationMatchMode.ALL.value,
            "conditions": [
                {
                    "field": EscalationField.VENUE_TAG.value,
                    "op": EscalationOperator.IN.value,
                    "value": ["main_auditorium", "needs_principal"],
                }
            ],
            "effect": {
                "requires_role": StaffRoleName.PRINCIPAL.value,
                "block_admin_only": True,
                "force_policy_id": None,
            },
            "priority": 10,
        },
        {
            "name": "Attendance above 500 needs Principal",
            "match": EscalationMatchMode.ALL.value,
            "conditions": [
                {
                    "field": EscalationField.ATTENDEES.value,
                    "op": EscalationOperator.GT.value,
                    "value": 500,
                }
            ],
            "effect": {
                "requires_role": StaffRoleName.PRINCIPAL.value,
                "block_admin_only": True,
                "force_policy_id": None,
            },
            "priority": 20,
        },
        {
            "name": "Booking total above Rs 1,00,000 needs Principal",
            "match": EscalationMatchMode.ALL.value,
            "conditions": [
                {
                    "field": EscalationField.TOTAL_PAISE.value,
                    "op": EscalationOperator.GT.value,
                    "value": 10_000_000,
                }
            ],
            "effect": {
                "requires_role": StaffRoleName.PRINCIPAL.value,
                "block_admin_only": True,
                "force_policy_id": None,
            },
            "priority": 30,
        },
        {
            "name": "Multi-day duration above 3 days needs Principal",
            "match": EscalationMatchMode.ALL.value,
            "conditions": [
                {
                    "field": EscalationField.DURATION_DAYS.value,
                    "op": EscalationOperator.GT.value,
                    "value": 3,
                }
            ],
            "effect": {
                "requires_role": StaffRoleName.PRINCIPAL.value,
                "block_admin_only": True,
                "force_policy_id": None,
            },
            "priority": 40,
        },
    ]
    for item in defaults:
        if item["name"] not in existing_names:
            db.add(EscalationRule(**item))
    await db.flush()


async def seed_settings(db: AsyncSession, default_policy: ApprovalPolicy) -> None:
    existing = {s.key for s in (await db.execute(select(Setting))).scalars().all()}
    now = utc_now()
    for key, spec in SETTINGS_REGISTRY.items():
        if key in existing:
            continue
        val = (
            str(default_policy.id)
            if key == "booking.default_approval_policy_id"
            else spec.default
        )
        db.add(Setting(key=key, value=val, version=1, updated_at=now))
        db.add(
            SettingVersion(
                key=key,
                version=1,
                value=val,
                change_note="Initial seeded default",
                created_at=now,
            )
        )
    await db.flush()


async def seed_accounts(db: AsyncSession, role_map: dict[str, StaffRole]) -> None:
    for email, name, role_enum, raw_password in DEV_STAFF_ACCOUNTS:
        existing_user = (
            await db.execute(select(User).where(User.email == email))
        ).scalar_one_or_none()
        if existing_user is None:
            user = User(
                name=name,
                email=email,
                role_type=UserRoleType.STAFF.value,
                auth_providers=[AuthProvider.PASSWORD.value],
                password_hash=hash_password(raw_password),
                is_verified=True,
            )
            db.add(user)
            await db.flush()
            db.add(Profile(user_id=user.id, organisation="SJB Institute of Technology"))
            db.add(UserRole(user_id=user.id, role_id=role_map[role_enum.value].id))
            totp_secret = deterministic_dev_totp_secret(email)
            db.add(
                StaffTotp(
                    user_id=user.id,
                    encrypted_secret=encrypt_secret(totp_secret),
                    is_enabled=True,
                    confirmed_at=utc_now(),
                    recovery_codes_hashes=[],
                )
            )
        elif email == "principal@sjbit.edu.in" and existing_user.name in {
            "Principal (SJBIT)",
            "Dr. Puttaraju K.",
        }:
            existing_user.name = name
    await db.flush()

    for email, phone, name, renter_type, raw_password, org, profession in DEV_RENTER_ACCOUNTS:
        existing_renter = (
            await db.execute(select(User).where(User.email == email))
        ).scalar_one_or_none()
        if existing_renter is None:
            renter = User(
                name=name,
                email=email,
                phone=phone,
                role_type=UserRoleType.RENTER.value,
                renter_type=renter_type.value,
                auth_providers=[
                    AuthProvider.PASSWORD.value,
                    AuthProvider.EMAIL_OTP.value,
                    AuthProvider.PHONE_OTP.value,
                ],
                password_hash=hash_password(raw_password),
                is_verified=True,
            )
            db.add(renter)
            await db.flush()
            db.add(
                Profile(
                    user_id=renter.id,
                    organisation=org,
                    profession=profession,
                    billing_state_code="29",
                    billing_state_name="Karnataka",
                )
            )
        else:
            if email == "renter.org@example.com" and existing_renter.name == "Bengaluru Tech Summit Org":
                existing_renter.name = name
            existing_prof = (
                await db.execute(select(Profile).where(Profile.user_id == existing_renter.id))
            ).scalar_one_or_none()
            if existing_prof is None:
                db.add(
                    Profile(
                        user_id=existing_renter.id,
                        organisation=org,
                        profession=profession,
                        billing_state_code="29",
                        billing_state_name="Karnataka",
                    )
                )
            else:
                if (
                    existing_prof.organisation
                    in {
                        None,
                        "",
                        "Karnataka Tech Association",
                        "Rotary Club of Kengeri",
                        "Independent Event Host",
                    }
                    and email != "renter.club@example.com"
                ) or not existing_prof.organisation:
                    existing_prof.organisation = org
                if not existing_prof.profession:
                    existing_prof.profession = profession
    await db.flush()


def _default_invoice_template_definition() -> dict[str, Any]:
    """Return canonical invoice template definition when invoices schema is available."""
    try:
        from app.modules.invoices.template_schema import DEFAULT_INVOICE_TEMPLATE_DICT

        return copy.deepcopy(DEFAULT_INVOICE_TEMPLATE_DICT)
    except ImportError:
        return {
            "paper_size": "A4",
            "margins_mm": {"top": 14, "right": 14, "bottom": 14, "left": 14},
            "font_family": "Inter",
            "accent_color": "#14233C",
            "watermark_paid": True,
            "blocks": [
                {"key": "institution_header", "label": "SJB Institute of Technology", "enabled": True, "order": 1},
                {"key": "invoice_meta", "label": "Tax Invoice", "enabled": True, "order": 2},
                {"key": "bill_to", "label": "Bill To", "enabled": True, "order": 3},
                {"key": "venue_event", "label": "Venue & Event Details", "enabled": True, "order": 4},
                {"key": "line_items", "label": "Charges", "enabled": True, "order": 5},
                {"key": "tax_breakdown", "label": "GST Breakdown", "enabled": True, "order": 6},
                {"key": "deposit_section", "label": "Refundable Security Deposit", "enabled": True, "order": 7},
                {"key": "totals", "label": "Total Payable", "enabled": True, "order": 8},
                {"key": "amount_in_words", "label": "Amount in Words", "enabled": True, "order": 9},
                {"key": "payment_details", "label": "Payment Reference", "enabled": True, "order": 10},
                {"key": "terms", "label": "Terms & Conditions", "enabled": True, "order": 11},
                {"key": "signature", "label": "Authorised Signatory", "enabled": True, "order": 12},
                {"key": "qr", "label": "Verification QR", "enabled": True, "order": 13},
                {"key": "footer", "label": "Footer", "enabled": True, "order": 14},
            ],
        }


async def seed_invoice_defaults(db: AsyncSession) -> None:
    fy = financial_year_label()
    counter = (
        await db.execute(select(InvoiceCounter).where(InvoiceCounter.financial_year == fy))
    ).scalar_one_or_none()
    if counter is None:
        db.add(InvoiceCounter(financial_year=fy, next_seq=1))

    tpl = (
        await db.execute(
            select(InvoiceTemplate).where(
                InvoiceTemplate.key == "default", InvoiceTemplate.version == 1
            )
        )
    ).scalar_one_or_none()
    if tpl is None:
        db.add(
            InvoiceTemplate(
                key="default",
                version=1,
                status=VersionedDocStatus.PUBLISHED.value,
                published_at=utc_now(),
                definition=_default_invoice_template_definition(),
            )
        )
    await db.flush()


async def run_seed_min(db: AsyncSession) -> None:
    role_map = await seed_rbac(db)
    standard_policy = await seed_approval_policies(db)
    await seed_escalation_rules(db)
    await seed_settings(db, standard_policy)
    await seed_accounts(db, role_map)
    await seed_invoice_defaults(db)
    await db.commit()


async def _main() -> None:
    configure_logging()
    factory = get_session_factory()
    async with factory() as session:
        await run_seed_min(session)
    await get_engine().dispose()
    logger.info("seed_min_complete")


if __name__ == "__main__":
    asyncio.run(_main())
