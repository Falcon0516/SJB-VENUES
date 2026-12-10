#!/usr/bin/env python3
"""Generates all ~157 hand-crafted 24x24 outline SVG icons (1.5px stroke, round caps/joins)
and emits packages/design_system/lib/icons/app_icons.dart."""

from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ICONS_DIR = ROOT / "assets" / "icons"
DART_OUT = ROOT / "lib" / "icons" / "app_icons.dart"

SVG_WRAP = (
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" '
    'fill="none" stroke="currentColor" stroke-width="1.5" '
    'stroke-linecap="round" stroke-linejoin="round">\n{body}\n</svg>\n'
)

# Every icon is hand-crafted on a 24x24 grid with 2px padding (coordinates 2..22).
ICONS: dict[str, tuple[str, str]] = {
    # --- Navigation and chrome ---
    "explore": (
        "Navigation & Chrome",
        '  <circle cx="12" cy="12" r="9"/>\n  <polygon points="15.5 8.5 13.4 13.4 8.5 15.5 10.6 10.6 15.5 8.5"/>',
    ),
    "customise": (
        "Navigation & Chrome",
        '  <line x1="4" y1="7" x2="20" y2="7"/>\n  <circle cx="9" cy="7" r="2" fill="none"/>\n  <line x1="4" y1="12" x2="20" y2="12"/>\n  <circle cx="15" cy="12" r="2" fill="none"/>\n  <line x1="4" y1="17" x2="20" y2="17"/>\n  <circle cx="11" cy="17" r="2" fill="none"/>',
    ),
    "bookings": (
        "Navigation & Chrome",
        '  <rect x="4" y="5" width="16" height="16" rx="2"/>\n  <line x1="4" y1="10" x2="20" y2="10"/>\n  <line x1="8" y1="3" x2="8" y2="6"/>\n  <line x1="16" y1="3" x2="16" y2="6"/>\n  <path d="M9 15l2 2 4-4"/>',
    ),
    "profile": (
        "Navigation & Chrome",
        '  <circle cx="12" cy="8.5" r="3.5"/>\n  <path d="M5 20a7 7 0 0 1 14 0"/>',
    ),
    "home": (
        "Navigation & Chrome",
        '  <path d="M3.5 10.5L12 3.5l8.5 7V19.5a1.5 1.5 0 0 1-1.5 1.5H5a1.5 1.5 0 0 1-1.5-1.5v-9z"/>\n  <path d="M9.5 21v-6.5h5V21"/>',
    ),
    "calendar": (
        "Navigation & Chrome",
        '  <rect x="3.5" y="5" width="17" height="15.5" rx="2"/>\n  <line x1="3.5" y1="10" x2="20.5" y2="10"/>\n  <line x1="8" y1="3" x2="8" y2="6.5"/>\n  <line x1="16" y1="3" x2="16" y2="6.5"/>',
    ),
    "calendar_add": (
        "Navigation & Chrome",
        '  <path d="M20 11.5V6.5a2 2 0 0 0-2-2H5.5a2 2 0 0 0-2 2v12a2 2 0 0 0 2 2H12"/>\n  <line x1="3.5" y1="9.5" x2="20" y2="9.5"/>\n  <line x1="8" y1="3" x2="8" y2="6"/>\n  <line x1="15.5" y1="3" x2="15.5" y2="6"/>\n  <line x1="17.5" y1="15" x2="17.5" y2="21"/>\n  <line x1="14.5" y1="18" x2="20.5" y2="18"/>',
    ),
    "bell": (
        "Navigation & Chrome",
        '  <path d="M6 10a6 6 0 1 1 12 0c0 4.5 2 6 2 6H4s2-1.5 2-6"/>\n  <path d="M10 19a2 2 0 0 0 4 0"/>',
    ),
    "search": (
        "Navigation & Chrome",
        '  <circle cx="10.5" cy="10.5" r="6.5"/>\n  <line x1="15.5" y1="15.5" x2="20.5" y2="20.5"/>',
    ),
    "filter": (
        "Navigation & Chrome",
        '  <polygon points="3.5 5 20.5 5 14 12.5 14 18.5 10 20 10 12.5 3.5 5"/>',
    ),
    "sliders": (
        "Navigation & Chrome",
        '  <line x1="4" y1="6" x2="20" y2="6"/>\n  <line x1="4" y1="12" x2="20" y2="12"/>\n  <line x1="4" y1="18" x2="20" y2="18"/>\n  <line x1="8" y1="4" x2="8" y2="8"/>\n  <line x1="15" y1="10" x2="15" y2="14"/>\n  <line x1="10" y1="16" x2="10" y2="20"/>',
    ),
    "close": (
        "Navigation & Chrome",
        '  <line x1="5.5" y1="5.5" x2="18.5" y2="18.5"/>\n  <line x1="18.5" y1="5.5" x2="5.5" y2="18.5"/>',
    ),
    "back": (
        "Navigation & Chrome",
        '  <line x1="19" y1="12" x2="5" y2="12"/>\n  <polyline points="11 6 5 12 11 18"/>',
    ),
    "forward": (
        "Navigation & Chrome",
        '  <line x1="5" y1="12" x2="19" y2="12"/>\n  <polyline points="13 6 19 12 13 18"/>',
    ),
    "chevron_down": (
        "Navigation & Chrome",
        '  <polyline points="6 9 12 15 18 9"/>',
    ),
    "chevron_up": (
        "Navigation & Chrome",
        '  <polyline points="6 15 12 9 18 15"/>',
    ),
    "chevron_left": (
        "Navigation & Chrome",
        '  <polyline points="15 6 9 12 15 18"/>',
    ),
    "chevron_right": (
        "Navigation & Chrome",
        '  <polyline points="9 6 15 12 9 18"/>',
    ),
    "more_horizontal": (
        "Navigation & Chrome",
        '  <circle cx="6" cy="12" r="1.2"/>\n  <circle cx="12" cy="12" r="1.2"/>\n  <circle cx="18" cy="12" r="1.2"/>',
    ),
    "menu": (
        "Navigation & Chrome",
        '  <line x1="4" y1="7" x2="20" y2="7"/>\n  <line x1="4" y1="12" x2="20" y2="12"/>\n  <line x1="4" y1="17" x2="20" y2="17"/>',
    ),
    "share": (
        "Navigation & Chrome",
        '  <circle cx="17.5" cy="5.5" r="2.2"/>\n  <circle cx="6.5" cy="12" r="2.2"/>\n  <circle cx="17.5" cy="18.5" r="2.2"/>\n  <line x1="8.5" y1="10.9" x2="15.5" y2="6.6"/>\n  <line x1="8.5" y1="13.1" x2="15.5" y2="17.4"/>',
    ),
    "download": (
        "Navigation & Chrome",
        '  <path d="M12 4v11"/>\n  <polyline points="7.5 11 12 15.5 16.5 11"/>\n  <path d="M4.5 17.5v1.5a1.5 1.5 0 0 0 1.5 1.5h12a1.5 1.5 0 0 0 1.5-1.5v-1.5"/>',
    ),
    "upload": (
        "Navigation & Chrome",
        '  <path d="M12 15.5V4"/>\n  <polyline points="7.5 8.5 12 4 16.5 8.5"/>\n  <path d="M4.5 17.5v1.5a1.5 1.5 0 0 0 1.5 1.5h12a1.5 1.5 0 0 0 1.5-1.5v-1.5"/>',
    ),
    "external_link": (
        "Navigation & Chrome",
        '  <path d="M14 4h6v6"/>\n  <line x1="10.5" y1="13.5" x2="20" y2="4"/>\n  <path d="M18 13.5V19a1.5 1.5 0 0 1-1.5 1.5H5A1.5 1.5 0 0 1 3.5 19V7.5A1.5 1.5 0 0 1 5 6h5.5"/>',
    ),
    "settings": (
        "Navigation & Chrome",
        '  <circle cx="12" cy="12" r="3"/>\n  <path d="M19.4 15a1.65 1.65 0 0 0 .33 1.82l.06.06a2 2 0 0 1-2.83 2.83l-.06-.06a1.65 1.65 0 0 0-1.82-.33 1.65 1.65 0 0 0-1 1.51V21a2 2 0 0 1-4 0v-.09a1.65 1.65 0 0 0-1-1.51 1.65 1.65 0 0 0-1.82.33l-.06.06a2 2 0 1 1-2.83-2.83l.06-.06a1.65 1.65 0 0 0 .33-1.82 1.65 1.65 0 0 0-1.51-1H3a2 2 0 0 1 0-4h.09a1.65 1.65 0 0 0 1.51-1 1.65 1.65 0 0 0-.33-1.82l-.06-.06a2 2 0 1 1 2.83-2.83l.06.06a1.65 1.65 0 0 0 1.82.33H9a1.65 1.65 0 0 0 1-1.51V3a2 2 0 0 1 4 0v.09a1.65 1.65 0 0 0 1 1.51 1.65 1.65 0 0 0 1.82-.33l.06-.06a2 2 0 0 1 2.83 2.83l-.06.06a1.65 1.65 0 0 0-.33 1.82V9c.26.6.77 1 1.51 1H21a2 2 0 0 1 0 4h-.09c-.74 0-1.25.4-1.51 1z"/>',
    ),
    "help": (
        "Navigation & Chrome",
        '  <circle cx="12" cy="12" r="9"/>\n  <path d="M9.5 9.2a2.6 2.6 0 0 1 5 1c0 1.8-2.5 2.2-2.5 3.8"/>\n  <circle cx="12" cy="17" r="0.6"/>',
    ),
    "logout": (
        "Navigation & Chrome",
        '  <path d="M9 20H5.5A1.5 1.5 0 0 1 4 18.5v-13A1.5 1.5 0 0 1 5.5 4H9"/>\n  <polyline points="15 8 19.5 12 15 16"/>\n  <line x1="9" y1="12" x2="19.5" y2="12"/>',
    ),
    "check": (
        "Navigation & Chrome",
        '  <polyline points="5 12.5 9.5 17 19 7.5"/>',
    ),
    "check_circle": (
        "Navigation & Chrome",
        '  <circle cx="12" cy="12" r="9"/>\n  <polyline points="8.5 12.2 11 14.7 15.8 9.8"/>',
    ),
    "alert": (
        "Navigation & Chrome",
        '  <path d="M10.4 4.2L2.8 17.5A1.8 1.8 0 0 0 4.4 20h15.2a1.8 1.8 0 0 0 1.6-2.5L13.6 4.2a1.8 1.8 0 0 0-3.2 0z"/>\n  <line x1="12" y1="9.5" x2="12" y2="13.5"/>\n  <circle cx="12" cy="16.8" r="0.6"/>',
    ),
    "info": (
        "Navigation & Chrome",
        '  <circle cx="12" cy="12" r="9"/>\n  <line x1="12" y1="11" x2="12" y2="16.5"/>\n  <circle cx="12" cy="8" r="0.6"/>',
    ),
    "clock": (
        "Navigation & Chrome",
        '  <circle cx="12" cy="12" r="9"/>\n  <polyline points="12 7 12 12 15.5 14"/>',
    ),
    "location_pin": (
        "Navigation & Chrome",
        '  <path d="M12 21s6.5-5.8 6.5-11.2a6.5 6.5 0 1 0-13 0C5.5 15.2 12 21 12 21z"/>\n  <circle cx="12" cy="9.8" r="2.2"/>',
    ),
    "phone": (
        "Navigation & Chrome",
        '  <path d="M5.5 4.5h3l1.5 4-2 1.5a11 11 0 0 0 6 6l1.5-2 4 1.5v3a1.5 1.5 0 0 1-1.6 1.5A15.5 15.5 0 0 1 4 6.1 1.5 1.5 0 0 1 5.5 4.5z"/>',
    ),
    "mail": (
        "Navigation & Chrome",
        '  <rect x="3.5" y="5.5" width="17" height="13" rx="2"/>\n  <polyline points="4.5 7 12 13 19.5 7"/>',
    ),
    "chat": (
        "Navigation & Chrome",
        '  <path d="M4.5 6.5A2 2 0 0 1 6.5 4.5h11a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2H9l-4.5 3.5V6.5z"/>',
    ),
    "video": (
        "Navigation & Chrome",
        '  <rect x="3.5" y="6.5" width="12.5" height="11" rx="2"/>\n  <polygon points="16 10 20.5 7.5 20.5 16.5 16 14 16 10"/>',
    ),
    "copy": (
        "Navigation & Chrome",
        '  <rect x="8.5" y="8.5" width="11" height="11" rx="2"/>\n  <path d="M5.5 15.5H5A1.5 1.5 0 0 1 3.5 14V5A1.5 1.5 0 0 1 5 3.5h9A1.5 1.5 0 0 1 15.5 5v.5"/>',
    ),
    "edit": (
        "Navigation & Chrome",
        '  <path d="M4 20h4l10.5-10.5a2 2 0 0 0-2.8-2.8L5.2 17.2 4 20z"/>\n  <line x1="13.5" y1="8.5" x2="16.5" y2="11.5"/>',
    ),
    "trash": (
        "Navigation & Chrome",
        '  <polyline points="4.5 6.5 19.5 6.5"/>\n  <path d="M9 6.5V4.5h6v2"/>\n  <path d="M6.5 6.5l1 13a1.5 1.5 0 0 0 1.5 1.5h6a1.5 1.5 0 0 0 1.5-1.5l1-13"/>\n  <line x1="10" y1="10.5" x2="10" y2="16.5"/>\n  <line x1="14" y1="10.5" x2="14" y2="16.5"/>',
    ),
    "plus": (
        "Navigation & Chrome",
        '  <line x1="12" y1="5" x2="12" y2="19"/>\n  <line x1="5" y1="12" x2="19" y2="12"/>',
    ),
    "minus": (
        "Navigation & Chrome",
        '  <line x1="5" y1="12" x2="19" y2="12"/>',
    ),
    "eye": (
        "Navigation & Chrome",
        '  <path d="M2.5 12s3.5-6 9.5-6 9.5 6 9.5 6-3.5 6-9.5 6-9.5-6-9.5-6z"/>\n  <circle cx="12" cy="12" r="2.6"/>',
    ),
    "eye_off": (
        "Navigation & Chrome",
        '  <path d="M3 3l18 18"/>\n  <path d="M10.2 6.2A9.8 9.8 0 0 1 12 6c6 0 9.5 6 9.5 6a16 16 0 0 1-3.3 3.9"/>\n  <path d="M6.3 7.8A15.4 15.4 0 0 0 2.5 12s3.5 6 9.5 6c1.6 0 3-.4 4.2-1"/>',
    ),
    "lock": (
        "Navigation & Chrome",
        '  <rect x="5" y="10.5" width="14" height="9.5" rx="2"/>\n  <path d="M8 10.5V7.5a4 4 0 0 1 8 0v3"/>',
    ),
    "shield_check": (
        "Navigation & Chrome",
        '  <path d="M12 3.5L5 6.5v5.5c0 4.5 3 7.5 7 9 4-1.5 7-4.5 7-9V6.5l-7-3z"/>\n  <polyline points="9 12 11 14 15 10"/>',
    ),
    "qr_code": (
        "Navigation & Chrome",
        '  <rect x="4" y="4" width="6" height="6" rx="1"/>\n  <rect x="14" y="4" width="6" height="6" rx="1"/>\n  <rect x="4" y="14" width="6" height="6" rx="1"/>\n  <path d="M14 14h2.5v2.5H14zM17.5 17.5H20V20M14 20h2M20 14v2"/>',
    ),
    "camera": (
        "Navigation & Chrome",
        '  <path d="M4 8.5a2 2 0 0 1 2-2h2l1.5-2h5l1.5 2h2a2 2 0 0 1 2 2v9a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2v-9z"/>\n  <circle cx="12" cy="13" r="3.2"/>',
    ),
    "image": (
        "Navigation & Chrome",
        '  <rect x="3.5" y="4.5" width="17" height="15" rx="2"/>\n  <circle cx="8.5" cy="9.5" r="1.5"/>\n  <polyline points="20.5 15.5 15.5 10.5 6 19.5"/>',
    ),
    "file": (
        "Navigation & Chrome",
        '  <path d="M6.5 3.5h7l4 4V19a1.5 1.5 0 0 1-1.5 1.5h-9.5A1.5 1.5 0 0 1 5 19V5A1.5 1.5 0 0 1 6.5 3.5z"/>\n  <polyline points="13.5 3.5 13.5 7.5 17.5 7.5"/>',
    ),
    "folder": (
        "Navigation & Chrome",
        '  <path d="M3.5 6.5a1.5 1.5 0 0 1 1.5-1.5h4.2l2 2H19a1.5 1.5 0 0 1 1.5 1.5v9A1.5 1.5 0 0 1 19 19H5a1.5 1.5 0 0 1-1.5-1.5v-11z"/>',
    ),
    "paperclip": (
        "Navigation & Chrome",
        '  <path d="M17.5 11.5l-7.2 7.2a4 4 0 0 1-5.6-5.6l8-8a2.7 2.7 0 0 1 3.8 3.8l-7.8 7.8a1.4 1.4 0 0 1-2-2l6.8-6.8"/>',
    ),
    "drag_handle": (
        "Navigation & Chrome",
        '  <circle cx="9" cy="6.5" r="1"/>\n  <circle cx="15" cy="6.5" r="1"/>\n  <circle cx="9" cy="12" r="1"/>\n  <circle cx="15" cy="12" r="1"/>\n  <circle cx="9" cy="17.5" r="1"/>\n  <circle cx="15" cy="17.5" r="1"/>',
    ),
    "sort": (
        "Navigation & Chrome",
        '  <line x1="4" y1="7" x2="20" y2="7"/>\n  <line x1="6.5" y1="12" x2="17.5" y2="12"/>\n  <line x1="9.5" y1="17" x2="14.5" y2="17"/>',
    ),
    "grid": (
        "Navigation & Chrome",
        '  <rect x="4" y="4" width="6.5" height="6.5" rx="1.2"/>\n  <rect x="13.5" y="4" width="6.5" height="6.5" rx="1.2"/>\n  <rect x="4" y="13.5" width="6.5" height="6.5" rx="1.2"/>\n  <rect x="13.5" y="13.5" width="6.5" height="6.5" rx="1.2"/>',
    ),
    "list": (
        "Navigation & Chrome",
        '  <line x1="8.5" y1="6.5" x2="20" y2="6.5"/>\n  <line x1="8.5" y1="12" x2="20" y2="12"/>\n  <line x1="8.5" y1="17.5" x2="20" y2="17.5"/>\n  <circle cx="4.8" cy="6.5" r="0.8"/>\n  <circle cx="4.8" cy="12" r="0.8"/>\n  <circle cx="4.8" cy="17.5" r="0.8"/>',
    ),
    "refresh": (
        "Navigation & Chrome",
        '  <path d="M20 11a8 8 0 0 0-14.5-4.5L4 8.5"/>\n  <polyline points="4 4.5 4 8.5 8 8.5"/>\n  <path d="M4 13a8 8 0 0 0 14.5 4.5L20 15.5"/>\n  <polyline points="20 19.5 20 15.5 16 15.5"/>',
    ),
    "undo": (
        "Navigation & Chrome",
        '  <polyline points="7 7 3.5 10.5 7 14"/>\n  <path d="M3.5 10.5H15a5 5 0 0 1 0 10H11"/>',
    ),
    "history": (
        "Navigation & Chrome",
        '  <path d="M4.5 12a7.5 7.5 0 1 0 2.2-5.3L4.5 8.8"/>\n  <polyline points="4.5 4.8 4.5 8.8 8.5 8.8"/>\n  <polyline points="12 8 12 12 15 13.8"/>',
    ),

    # --- Venue categories ---
    "auditorium": (
        "Venue Categories",
        '  <path d="M4 20V11a8 8 0 0 1 16 0v9"/>\n  <path d="M2.5 20h19"/>\n  <path d="M8 20v-6.5a4 4 0 0 1 8 0V20"/>\n  <line x1="12" y1="3" x2="12" y2="5.5"/>',
    ),
    "seminar_hall": (
        "Venue Categories",
        '  <rect x="3.5" y="4.5" width="17" height="10" rx="1.5"/>\n  <line x1="7" y1="18.5" x2="17" y2="18.5"/>\n  <line x1="12" y1="14.5" x2="12" y2="18.5"/>\n  <line x1="7.5" y1="9.5" x2="16.5" y2="9.5"/>',
    ),
    "gallery": (
        "Venue Categories",
        '  <path d="M4 19.5h16"/>\n  <path d="M6 19.5V10.5a6 6 0 0 1 12 0v9"/>\n  <rect x="9.5" y="12.5" width="5" height="7"/>',
    ),
    "sports": (
        "Venue Categories",
        '  <rect x="3.5" y="5.5" width="17" height="13" rx="2"/>\n  <line x1="12" y1="5.5" x2="12" y2="18.5"/>\n  <circle cx="12" cy="12" r="2.5"/>',
    ),
    "conference": (
        "Venue Categories",
        '  <ellipse cx="12" cy="12" rx="6.5" ry="3.5"/>\n  <circle cx="12" cy="5.5" r="1.2"/>\n  <circle cx="12" cy="18.5" r="1.2"/>\n  <circle cx="4.5" cy="12" r="1.2"/>\n  <circle cx="19.5" cy="12" r="1.2"/>',
    ),
    "outdoor": (
        "Venue Categories",
        '  <path d="M4 18.5h16"/>\n  <path d="M12 18.5v-5"/>\n  <path d="M7.5 13.5a4.5 4.5 0 0 1 9 0z"/>\n  <circle cx="17.5" cy="6.5" r="2"/>',
    ),

    # --- Facilities ---
    "wifi": (
        "Facilities",
        '  <path d="M3.5 9.5a12.5 12.5 0 0 1 17 0"/>\n  <path d="M6.8 13a8 8 0 0 1 10.4 0"/>\n  <path d="M10 16.5a3.5 3.5 0 0 1 4 0"/>\n  <circle cx="12" cy="19.2" r="0.8"/>',
    ),
    "parking": (
        "Facilities",
        '  <rect x="4" y="4" width="16" height="16" rx="2.5"/>\n  <path d="M9.5 16V8h3.2a2.5 2.5 0 0 1 0 5H9.5"/>',
    ),
    "air_conditioning": (
        "Facilities",
        '  <rect x="3.5" y="5" width="17" height="7" rx="1.5"/>\n  <line x1="7" y1="9" x2="17" y2="9"/>\n  <path d="M7 15c0 2-1.5 2.5-1.5 4"/>\n  <path d="M12 15c0 2-1.5 2.5-1.5 4"/>\n  <path d="M17 15c0 2-1.5 2.5-1.5 4"/>',
    ),
    "projector": (
        "Facilities",
        '  <rect x="3.5" y="8" width="17" height="7.5" rx="1.5"/>\n  <circle cx="14.5" cy="11.8" r="2"/>\n  <line x1="6.5" y1="11.8" x2="9.5" y2="11.8"/>\n  <line x1="7" y1="15.5" x2="6" y2="18"/>\n  <line x1="17" y1="15.5" x2="18" y2="18"/>',
    ),
    "lcd_screen": (
        "Facilities",
        '  <rect x="3.5" y="5" width="17" height="11" rx="1.5"/>\n  <line x1="9" y1="19.5" x2="15" y2="19.5"/>\n  <line x1="12" y1="16" x2="12" y2="19.5"/>',
    ),
    "microphone": (
        "Facilities",
        '  <rect x="9.5" y="3.5" width="5" height="9" rx="2.5"/>\n  <path d="M6.5 11.5a5.5 5.5 0 0 0 11 0"/>\n  <line x1="12" y1="17" x2="12" y2="20.5"/>\n  <line x1="9" y1="20.5" x2="15" y2="20.5"/>',
    ),
    "speakers": (
        "Facilities",
        '  <rect x="6" y="3.5" width="12" height="17" rx="2"/>\n  <circle cx="12" cy="14" r="3.2"/>\n  <circle cx="12" cy="7.5" r="1.2"/>',
    ),
    "stage": (
        "Facilities",
        '  <path d="M4 5.5c2 2.5 5 3.5 8 3.5s6-1 8-3.5"/>\n  <rect x="3.5" y="13.5" width="17" height="5.5" rx="1"/>\n  <line x1="6" y1="5.5" x2="6" y2="13.5"/>\n  <line x1="18" y1="5.5" x2="18" y2="13.5"/>',
    ),
    "lighting": (
        "Facilities",
        '  <path d="M8.5 14a4.5 4.5 0 1 1 7 0c-.8.9-1.2 1.8-1.2 3H9.7c0-1.2-.4-2.1-1.2-3z"/>\n  <line x1="9.8" y1="20" x2="14.2" y2="20"/>\n  <line x1="12" y1="2.5" x2="12" y2="4"/>',
    ),
    "live_streaming": (
        "Facilities",
        '  <circle cx="12" cy="12" r="2"/>\n  <path d="M8.5 8.5a5 5 0 0 0 0 7"/>\n  <path d="M15.5 8.5a5 5 0 0 1 0 7"/>\n  <path d="M5.5 5.5a9.2 9.2 0 0 0 0 13"/>\n  <path d="M18.5 5.5a9.2 9.2 0 0 1 0 13"/>',
    ),
    "power_backup": (
        "Facilities",
        '  <polygon points="13 3.5 6 13 11.5 13 10.5 20.5 18 10.5 12.5 10.5 13 3.5"/>',
    ),
    "restrooms": (
        "Facilities",
        '  <circle cx="8" cy="6" r="1.6"/>\n  <path d="M6 10h4v4.5H9v4.5H7v-4.5H6V10z"/>\n  <circle cx="16" cy="6" r="1.6"/>\n  <path d="M14 10h4l1 5h-2v4h-2v-4h-2l1-5z"/>',
    ),
    "wheelchair_access": (
        "Facilities",
        '  <circle cx="10.5" cy="5.5" r="1.5"/>\n  <path d="M10.5 9v5.5h5l2 4.5"/>\n  <path d="M10.5 11.5h4"/>\n  <path d="M13.5 17.2a4.5 4.5 0 1 1-5-5.7"/>',
    ),
    "lift": (
        "Facilities",
        '  <rect x="4.5" y="3.5" width="15" height="17" rx="2"/>\n  <polyline points="9 10.5 12 7.5 15 10.5"/>\n  <polyline points="9 13.5 12 16.5 15 13.5"/>',
    ),
    "green_room": (
        "Facilities",
        '  <rect x="5" y="4" width="14" height="16" rx="2"/>\n  <circle cx="12" cy="10" r="2.5"/>\n  <path d="M8.5 17a3.5 3.5 0 0 1 7 0"/>',
    ),
    "catering_space": (
        "Facilities",
        '  <line x1="7" y1="4" x2="7" y2="20"/>\n  <path d="M5 4v4a2 2 0 0 0 4 0V4"/>\n  <path d="M16 4v16"/>\n  <path d="M16 4c2 0 3 2 3 4.5S18 12 16 12"/>',
    ),
    "cctv": (
        "Facilities",
        '  <path d="M4 9.5L16.5 5l3 6.5-12.5 4.5z"/>\n  <line x1="8" y1="15.5" x2="8" y2="19.5"/>\n  <line x1="5" y1="19.5" x2="10.5" y2="19.5"/>',
    ),
    "fire_safety": (
        "Facilities",
        '  <path d="M12.5 3.5c1.5 3 4.5 4.5 4.5 9a5 5 0 1 1-10 0c0-2 1-4 2.5-5.5 0 2 1 3 2 3 0-2.5.5-4.5 1-6.5z"/>',
    ),
    "whiteboard": (
        "Facilities",
        '  <rect x="4" y="4.5" width="16" height="11" rx="1.5"/>\n  <line x1="8" y1="15.5" x2="6.5" y2="20"/>\n  <line x1="16" y1="15.5" x2="17.5" y2="20"/>\n  <line x1="8" y1="9" x2="14" y2="9"/>',
    ),
    "podium": (
        "Facilities",
        '  <path d="M6.5 9h11l-1.5 10.5h-8L6.5 9z"/>\n  <line x1="5" y1="9" x2="19" y2="9"/>\n  <path d="M12 9V5.5a1.5 1.5 0 0 1 1.5-1.5H15"/>',
    ),
    "seating_theatre": (
        "Facilities",
        '  <line x1="6" y1="5" x2="18" y2="5"/>\n  <circle cx="7" cy="10.5" r="1.2"/>\n  <circle cx="12" cy="10.5" r="1.2"/>\n  <circle cx="17" cy="10.5" r="1.2"/>\n  <circle cx="7" cy="16.5" r="1.2"/>\n  <circle cx="12" cy="16.5" r="1.2"/>\n  <circle cx="17" cy="16.5" r="1.2"/>',
    ),
    "seating_classroom": (
        "Facilities",
        '  <rect x="4.5" y="5" width="6.5" height="3" rx="0.8"/>\n  <rect x="13" y="5" width="6.5" height="3" rx="0.8"/>\n  <rect x="4.5" y="13" width="6.5" height="3" rx="0.8"/>\n  <rect x="13" y="13" width="6.5" height="3" rx="0.8"/>',
    ),
    "seating_banquet": (
        "Facilities",
        '  <circle cx="12" cy="12" r="4.5"/>\n  <circle cx="12" cy="4.5" r="1"/>\n  <circle cx="12" cy="19.5" r="1"/>\n  <circle cx="4.5" cy="12" r="1"/>\n  <circle cx="19.5" cy="12" r="1"/>',
    ),
    "seating_cabaret": (
        "Facilities",
        '  <circle cx="12" cy="12" r="4"/>\n  <circle cx="6.5" cy="8.5" r="1"/>\n  <circle cx="17.5" cy="8.5" r="1"/>\n  <circle cx="12" cy="18.5" r="1"/>',
    ),

    # --- Add-ons ---
    "chair": (
        "Add-ons",
        '  <path d="M7.5 4.5v8h9v-8"/>\n  <line x1="7.5" y1="12.5" x2="7.5" y2="19.5"/>\n  <line x1="16.5" y1="12.5" x2="16.5" y2="19.5"/>\n  <line x1="7.5" y1="8.5" x2="16.5" y2="8.5"/>',
    ),
    "table": (
        "Add-ons",
        '  <rect x="3.5" y="8" width="17" height="3" rx="1"/>\n  <line x1="6" y1="11" x2="6" y2="18.5"/>\n  <line x1="18" y1="11" x2="18" y2="18.5"/>',
    ),
    "wireless_mic": (
        "Add-ons",
        '  <rect x="10" y="6" width="4" height="10" rx="2"/>\n  <line x1="12" y1="16" x2="12" y2="20"/>\n  <path d="M6.5 7.5a6.5 6.5 0 0 1 11 0"/>',
    ),
    "podium_addon": (
        "Add-ons",
        '  <path d="M7 9.5h10l-1 10H8L7 9.5z"/>\n  <line x1="5.5" y1="9.5" x2="18.5" y2="9.5"/>\n  <line x1="12" y1="4.5" x2="12" y2="9.5"/>',
    ),
    "spotlight": (
        "Add-ons",
        '  <path d="M5 7l8-3 2 6-8 3z"/>\n  <line x1="15" y1="11" x2="20" y2="16"/>\n  <line x1="12" y1="13" x2="15" y2="19"/>\n  <line x1="8" y1="14" x2="8" y2="20"/>',
    ),
    "camera_tripod": (
        "Add-ons",
        '  <rect x="5" y="4.5" width="14" height="8" rx="1.5"/>\n  <circle cx="12" cy="8.5" r="2"/>\n  <line x1="12" y1="12.5" x2="12" y2="20"/>\n  <line x1="12" y1="13" x2="7" y2="20"/>\n  <line x1="12" y1="13" x2="17" y2="20"/>',
    ),
    "stage_platform": (
        "Add-ons",
        '  <rect x="3.5" y="10" width="17" height="4" rx="1"/>\n  <line x1="5.5" y1="14" x2="5.5" y2="18.5"/>\n  <line x1="12" y1="14" x2="12" y2="18.5"/>\n  <line x1="18.5" y1="14" x2="18.5" y2="18.5"/>',
    ),
    "ac_unit": (
        "Add-ons",
        '  <rect x="4" y="4.5" width="16" height="15" rx="2"/>\n  <circle cx="12" cy="12" r="4"/>\n  <line x1="12" y1="8" x2="12" y2="16"/>\n  <line x1="8" y1="12" x2="16" y2="12"/>',
    ),
    "generator": (
        "Add-ons",
        '  <rect x="4" y="6.5" width="16" height="12" rx="2"/>\n  <polyline points="12.5 9.5 10 12.5 13.5 12.5 11.5 15.5"/>\n  <line x1="8" y1="4.5" x2="16" y2="4.5"/>',
    ),
    "registration_desk": (
        "Add-ons",
        '  <rect x="3.5" y="10" width="17" height="8.5" rx="1.5"/>\n  <circle cx="12" cy="6" r="2"/>\n  <line x1="8" y1="14" x2="16" y2="14"/>',
    ),

    # --- Booking and money ---
    "ticket_pass": (
        "Booking & Money",
        '  <path d="M4 7.5A1.5 1.5 0 0 1 5.5 6h13A1.5 1.5 0 0 1 20 7.5V10a2 2 0 0 0 0 4v2.5A1.5 1.5 0 0 1 18.5 18h-13A1.5 1.5 0 0 1 4 16.5V14a2 2 0 0 0 0-4V7.5z"/>\n  <line x1="10" y1="6.5" x2="10" y2="17.5" stroke-dasharray="2 2"/>',
    ),
    "receipt": (
        "Booking & Money",
        '  <path d="M5.5 3.5h13v17l-2.2-1.5-2.1 1.5-2.2-1.5-2.2 1.5-2.1-1.5-2.2 1.5v-17z"/>\n  <line x1="8.5" y1="8" x2="15.5" y2="8"/>\n  <line x1="8.5" y1="11.5" x2="15.5" y2="11.5"/>\n  <line x1="8.5" y1="15" x2="12.5" y2="15"/>',
    ),
    "rupee": (
        "Booking & Money",
        '  <line x1="7" y1="5.5" x2="17" y2="5.5"/>\n  <line x1="7" y1="9.5" x2="17" y2="9.5"/>\n  <path d="M7 5.5h4.5a3.5 3.5 0 0 1 0 7H7l6.5 6.5"/>',
    ),
    "wallet": (
        "Booking & Money",
        '  <rect x="3.5" y="6" width="17" height="12.5" rx="2"/>\n  <path d="M15 10.5h5.5v3.5H15a1.8 1.8 0 0 1 0-3.5z"/>',
    ),
    "card": (
        "Booking & Money",
        '  <rect x="3.5" y="5.5" width="17" height="13" rx="2"/>\n  <line x1="3.5" y1="10" x2="20.5" y2="10"/>\n  <line x1="7" y1="14.5" x2="11" y2="14.5"/>',
    ),
    "upi": (
        "Booking & Money",
        '  <polygon points="8 4.5 14.5 12 8 19.5 10.5 12 8 4.5"/>\n  <polyline points="13.5 6.5 18 12 13.5 17.5"/>',
    ),
    "bank": (
        "Booking & Money",
        '  <polygon points="12 4 4 8.5 20 8.5 12 4"/>\n  <line x1="6" y1="11" x2="6" y2="17.5"/>\n  <line x1="10" y1="11" x2="10" y2="17.5"/>\n  <line x1="14" y1="11" x2="14" y2="17.5"/>\n  <line x1="18" y1="11" x2="18" y2="17.5"/>\n  <line x1="4" y1="19.5" x2="20" y2="19.5"/>',
    ),
    "refund": (
        "Booking & Money",
        '  <path d="M4.5 11.5a7.5 7.5 0 1 1 2.2 5.3"/>\n  <polyline points="4.5 7 4.5 11.5 9 11.5"/>\n  <line x1="10" y1="10" x2="14.5" y2="10"/>\n  <path d="M10 10h2.5a2 2 0 0 1 0 4H10l3.5 3"/>',
    ),
    "deposit": (
        "Booking & Money",
        '  <rect x="4" y="6" width="16" height="12" rx="2"/>\n  <circle cx="12" cy="12" r="2.8"/>\n  <line x1="7" y1="9" x2="7" y2="9.1"/>\n  <line x1="17" y1="15" x2="17" y2="15.1"/>',
    ),
    "discount": (
        "Booking & Money",
        '  <path d="M11.5 4H5a1 1 0 0 0-1 1v6.5l8.5 8.5a1.5 1.5 0 0 0 2.1 0l5.4-5.4a1.5 1.5 0 0 0 0-2.1L11.5 4z"/>\n  <circle cx="8" cy="8" r="1"/>',
    ),
    "hourglass": (
        "Booking & Money",
        '  <line x1="6.5" y1="4" x2="17.5" y2="4"/>\n  <line x1="6.5" y1="20" x2="17.5" y2="20"/>\n  <path d="M7.5 4c0 4.5 4.5 5 4.5 8s-4.5 3.5-4.5 8"/>\n  <path d="M16.5 4c0 4.5-4.5 5-4.5 8s4.5 3.5 4.5 8"/>',
    ),
    "timeline": (
        "Booking & Money",
        '  <line x1="7" y1="5" x2="7" y2="19"/>\n  <circle cx="7" cy="6.5" r="1.5"/>\n  <circle cx="7" cy="12" r="1.5"/>\n  <circle cx="7" cy="17.5" r="1.5"/>\n  <line x1="11.5" y1="6.5" x2="19" y2="6.5"/>\n  <line x1="11.5" y1="12" x2="17.5" y2="12"/>\n  <line x1="11.5" y1="17.5" x2="19" y2="17.5"/>',
    ),
    "stamp_approved": (
        "Booking & Money",
        '  <circle cx="12" cy="12" r="8.5"/>\n  <polyline points="8.5 12.2 10.8 14.5 15.8 9.5"/>',
    ),
    "stamp_rejected": (
        "Booking & Money",
        '  <circle cx="12" cy="12" r="8.5"/>\n  <line x1="9" y1="9" x2="15" y2="15"/>\n  <line x1="15" y1="9" x2="9" y2="15"/>',
    ),
    "forward_to_principal": (
        "Booking & Money",
        '  <path d="M4 18.5V11a7 7 0 0 1 7-7h5"/>\n  <polyline points="13 1 16.5 4 13 7"/>\n  <circle cx="17.5" cy="15.5" r="3"/>',
    ),
    "request_changes": (
        "Booking & Money",
        '  <path d="M14 4H6a2 2 0 0 0-2 2v12a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2v-6"/>\n  <path d="M12 14l7.5-7.5a1.8 1.8 0 0 0-2.5-2.5L9.5 11.5 9 14.5 12 14z"/>',
    ),
    "note": (
        "Booking & Money",
        '  <path d="M5 4h14v11.5L14.5 20H5V4z"/>\n  <polyline points="14.5 20 14.5 15.5 19 15.5"/>\n  <line x1="8" y1="9" x2="16" y2="9"/>\n  <line x1="8" y1="12.5" x2="13" y2="12.5"/>',
    ),
    "call_log": (
        "Booking & Money",
        '  <path d="M5 5h3l1.2 3.5-1.8 1.3a9 9 0 0 0 4.8 4.8l1.3-1.8L17 14v3a1.5 1.5 0 0 1-1.5 1.5A12.5 12.5 0 0 1 3.5 6.5 1.5 1.5 0 0 1 5 5z"/>\n  <line x1="14" y1="6" x2="20" y2="6"/>\n  <line x1="14" y1="9.5" x2="18.5" y2="9.5"/>',
    ),

    # --- Staff ---
    "dashboard": (
        "Staff",
        '  <rect x="4" y="4" width="7" height="9" rx="1.5"/>\n  <rect x="13" y="4" width="7" height="5" rx="1.5"/>\n  <rect x="13" y="11" width="7" height="9" rx="1.5"/>\n  <rect x="4" y="15" width="7" height="5" rx="1.5"/>',
    ),
    "inbox": (
        "Staff",
        '  <path d="M4.5 13l2-8h11l2 8v5.5a1.5 1.5 0 0 1-1.5 1.5H6a1.5 1.5 0 0 1-1.5-1.5V13z"/>\n  <path d="M4.5 13h4.2l1.3 2h4l1.3-2h4.2"/>',
    ),
    "queue": (
        "Staff",
        '  <rect x="4" y="4.5" width="16" height="4" rx="1"/>\n  <rect x="4" y="10.5" width="16" height="4" rx="1"/>\n  <line x1="6" y1="18" x2="18" y2="18"/>',
    ),
    "venue_admin": (
        "Staff",
        '  <path d="M4 20V8.5L12 4l8 4.5V20"/>\n  <line x1="3" y1="20" x2="21" y2="20"/>\n  <rect x="9.5" y="12.5" width="5" height="7.5"/>',
    ),
    "content_admin": (
        "Staff",
        '  <rect x="4" y="4" width="16" height="16" rx="2"/>\n  <line x1="7.5" y1="8.5" x2="16.5" y2="8.5"/>\n  <line x1="7.5" y1="12.5" x2="16.5" y2="12.5"/>\n  <line x1="7.5" y1="16.5" x2="12.5" y2="16.5"/>',
    ),
    "pricing_admin": (
        "Staff",
        '  <path d="M4 12V5a1 1 0 0 1 1-1h7l8 8-7 7-9-7z"/>\n  <circle cx="8.5" cy="8.5" r="1"/>',
    ),
    "payments_admin": (
        "Staff",
        '  <rect x="3.5" y="5.5" width="17" height="13" rx="2"/>\n  <line x1="3.5" y1="9.5" x2="20.5" y2="9.5"/>\n  <polyline points="12 13 14 15 17 12"/>',
    ),
    "reports": (
        "Staff",
        '  <line x1="4" y1="19.5" x2="20" y2="19.5"/>\n  <rect x="6" y="12" width="3" height="7.5" rx="0.5"/>\n  <rect x="10.5" y="8" width="3" height="11.5" rx="0.5"/>\n  <rect x="15" y="5" width="3" height="14.5" rx="0.5"/>',
    ),
    "users_admin": (
        "Staff",
        '  <circle cx="9.5" cy="8" r="3"/>\n  <path d="M4 19a5.5 5.5 0 0 1 11 0"/>\n  <circle cx="16.5" cy="9" r="2.2"/>\n  <path d="M16.5 13.5a4 4 0 0 1 3.8 4.5"/>',
    ),
    "roles": (
        "Staff",
        '  <circle cx="8.5" cy="14" r="3.5"/>\n  <path d="M11.5 11.5L19 4"/>\n  <line x1="16" y1="7" x2="18.5" y2="9.5"/>\n  <line x1="14" y1="9" x2="16.5" y2="11.5"/>',
    ),
    "audit": (
        "Staff",
        '  <path d="M6 3.5h12v17H6z"/>\n  <line x1="9" y1="8" x2="15" y2="8"/>\n  <line x1="9" y1="12" x2="15" y2="12"/>\n  <polyline points="9 16 10.5 17.5 13.5 14.5"/>',
    ),
    "rules": (
        "Staff",
        '  <path d="M5 6h5v5H5zM14 13h5v5h-5z"/>\n  <path d="M10 8.5h4a2 2 0 0 1 2 2V13"/>',
    ),
    "workflow": (
        "Staff",
        '  <circle cx="6" cy="6" r="2.2"/>\n  <circle cx="18" cy="6" r="2.2"/>\n  <circle cx="12" cy="18" r="2.2"/>\n  <path d="M8.2 6h7.6M7.2 7.8l3.6 8.2M16.8 7.8l-3.6 8.2"/>',
    ),
    "invoice_design": (
        "Staff",
        '  <path d="M5.5 3.5h13v17h-13z"/>\n  <line x1="8.5" y1="7.5" x2="15.5" y2="7.5"/>\n  <rect x="8.5" y="10.5" width="7" height="4"/>\n  <line x1="8.5" y1="17" x2="13.5" y2="17"/>',
    ),
    "branding": (
        "Staff",
        '  <path d="M6 19.5V10.5a6 6 0 0 1 12 0v9"/>\n  <line x1="4.5" y1="19.5" x2="19.5" y2="19.5"/>',
    ),
    "integrations": (
        "Staff",
        '  <path d="M9 7V4.5M15 7V4.5M7 7h10v4a5 5 0 0 1-10 0V7z"/>\n  <line x1="12" y1="16" x2="12" y2="20"/>',
    ),
    "flag": (
        "Staff",
        '  <line x1="5.5" y1="4" x2="5.5" y2="20"/>\n  <path d="M5.5 4.5h12l-2 4 2 4h-12"/>',
    ),

    # --- Extended domain & utility icons (to reach ~150+ complete suite) ---
    "arrow_up_right": (
        "Navigation & Chrome",
        '  <line x1="7" y1="17" x2="17" y2="7"/>\n  <polyline points="9 7 17 7 17 15"/>',
    ),
    "star": (
        "Navigation & Chrome",
        '  <polygon points="12 3.8 14.5 9 20.2 9.8 16 13.8 17 19.5 12 16.8 7 19.5 8 13.8 3.8 9.8 9.5 9 12 3.8"/>',
    ),
    "building": (
        "Venue Categories",
        '  <rect x="5" y="3.5" width="14" height="17" rx="1"/>\n  <line x1="9" y1="7.5" x2="9.1" y2="7.5"/>\n  <line x1="12" y1="7.5" x2="12.1" y2="7.5"/>\n  <line x1="15" y1="7.5" x2="15.1" y2="7.5"/>\n  <line x1="9" y1="11.5" x2="9.1" y2="11.5"/>\n  <line x1="12" y1="11.5" x2="12.1" y2="11.5"/>\n  <line x1="15" y1="11.5" x2="15.1" y2="11.5"/>\n  <path d="M10 20.5v-4h4v4"/>',
    ),
    "users": (
        "Staff",
        '  <circle cx="9" cy="8.5" r="3"/>\n  <path d="M3.5 19a5.5 5.5 0 0 1 11 0"/>\n  <circle cx="16.5" cy="9.5" r="2.2"/>\n  <path d="M16 14a4 4 0 0 1 4.5 5"/>',
    ),
    "user_check": (
        "Staff",
        '  <circle cx="9.5" cy="8" r="3.2"/>\n  <path d="M4 19a5.5 5.5 0 0 1 11 0"/>\n  <polyline points="15.5 11.5 17.5 13.5 21 9.5"/>',
    ),
    "user_plus": (
        "Staff",
        '  <circle cx="9.5" cy="8" r="3.2"/>\n  <path d="M4 19a5.5 5.5 0 0 1 11 0"/>\n  <line x1="18" y1="9" x2="18" y2="15"/>\n  <line x1="15" y1="12" x2="21" y2="12"/>',
    ),
    "sun": (
        "Navigation & Chrome",
        '  <circle cx="12" cy="12" r="4"/>\n  <line x1="12" y1="3" x2="12" y2="5"/>\n  <line x1="12" y1="19" x2="12" y2="21"/>\n  <line x1="3" y1="12" x2="5" y2="12"/>\n  <line x1="19" y1="12" x2="21" y2="12"/>\n  <line x1="5.6" y1="5.6" x2="7.1" y2="7.1"/>\n  <line x1="16.9" y1="16.9" x2="18.4" y2="18.4"/>\n  <line x1="18.4" y1="5.6" x2="16.9" y2="7.1"/>\n  <line x1="7.1" y1="16.9" x2="5.6" y2="18.4"/>',
    ),
    "moon": (
        "Navigation & Chrome",
        '  <path d="M19.5 14.5A7.5 7.5 0 0 1 9.5 4.5a7.5 7.5 0 1 0 10 10z"/>',
    ),
    "desktop": (
        "Navigation & Chrome",
        '  <rect x="3" y="4.5" width="18" height="12" rx="1.5"/>\n  <line x1="8" y1="19.5" x2="16" y2="19.5"/>\n  <line x1="12" y1="16.5" x2="12" y2="19.5"/>',
    ),
    "mobile": (
        "Navigation & Chrome",
        '  <rect x="7" y="3" width="10" height="18" rx="2"/>\n  <line x1="10.5" y1="17.5" x2="13.5" y2="17.5"/>',
    ),
    "offline": (
        "Navigation & Chrome",
        '  <line x1="3" y1="3" x2="21" y2="21"/>\n  <path d="M8.5 8.5a11.5 11.5 0 0 1 12 1"/>\n  <path d="M3.5 9.5a12.5 12.5 0 0 1 3-2.1"/>\n  <path d="M7.5 13.5a7 7 0 0 1 6-.8"/>\n  <circle cx="12" cy="18.5" r="0.8"/>',
    ),
    "calendar_check": (
        "Booking & Money",
        '  <rect x="3.5" y="5" width="17" height="15.5" rx="2"/>\n  <line x1="3.5" y1="10" x2="20.5" y2="10"/>\n  <line x1="8" y1="3" x2="8" y2="6.5"/>\n  <line x1="16" y1="3" x2="16" y2="6.5"/>\n  <polyline points="9 14.8 11 16.8 15.2 12.5"/>',
    ),
    "calendar_x": (
        "Booking & Money",
        '  <rect x="3.5" y="5" width="17" height="15.5" rx="2"/>\n  <line x1="3.5" y1="10" x2="20.5" y2="10"/>\n  <line x1="8" y1="3" x2="8" y2="6.5"/>\n  <line x1="16" y1="3" x2="16" y2="6.5"/>\n  <line x1="9.5" y1="12.5" x2="14.5" y2="17.5"/>\n  <line x1="14.5" y1="12.5" x2="9.5" y2="17.5"/>',
    ),
    "document_id": (
        "Booking & Money",
        '  <rect x="3.5" y="5" width="17" height="14" rx="2"/>\n  <circle cx="8.5" cy="11" r="1.8"/>\n  <path d="M6 15.5a2.8 2.8 0 0 1 5 0"/>\n  <line x1="13.5" y1="10" x2="17.5" y2="10"/>\n  <line x1="13.5" y1="14" x2="17.5" y2="14"/>',
    ),
    "printer": (
        "Staff",
        '  <polyline points="7 8 7 4 17 4 17 8"/>\n  <rect x="4" y="8" width="16" height="8" rx="1.5"/>\n  <rect x="7" y="13.5" width="10" height="6.5"/>',
    ),
    "send": (
        "Navigation & Chrome",
        '  <polygon points="20.5 4 3.5 11.5 10.5 13.5 13 20.5 20.5 4"/>\n  <line x1="10.5" y1="13.5" x2="20.5" y2="4"/>',
    ),
    "archive": (
        "Staff",
        '  <rect x="3.5" y="4.5" width="17" height="4" rx="1"/>\n  <path d="M5 8.5v10a1.5 1.5 0 0 0 1.5 1.5h11a1.5 1.5 0 0 0 1.5-1.5v-10"/>\n  <line x1="10" y1="12.5" x2="14" y2="12.5"/>',
    ),
    "layers": (
        "Staff",
        '  <polygon points="12 4 3.5 8.5 12 13 20.5 8.5 12 4"/>\n  <polyline points="3.5 12.5 12 17 20.5 12.5"/>\n  <polyline points="3.5 16.5 12 21 20.5 16.5"/>',
    ),
    "check_double": (
        "Navigation & Chrome",
        '  <polyline points="3.5 12.5 7.5 16.5 15.5 8"/>\n  <polyline points="9.5 12.5 13.5 16.5 21 8"/>',
    ),
    "bookmark": (
        "Navigation & Chrome",
        '  <path d="M6.5 4.5A1.5 1.5 0 0 1 8 3h8a1.5 1.5 0 0 1 1.5 1.5V20l-5.5-3.5L6.5 20V4.5z"/>',
    ),
    "compass": (
        "Navigation & Chrome",
        '  <circle cx="12" cy="12" r="9"/>\n  <polygon points="15 9 13 13 9 15 11 11 15 9"/>',
    ),
}


def to_camel(snake: str) -> str:
    parts = snake.split("_")
    return parts[0] + "".join(p.capitalize() for p in parts[1:])


def main() -> None:
    ICONS_DIR.mkdir(parents=True, exist_ok=True)
    DART_OUT.parent.mkdir(parents=True, exist_ok=True)

    for name, (_, body) in ICONS.items():
        (ICONS_DIR / f"{name}.svg").write_text(SVG_WRAP.format(body=body), encoding="utf-8")

    entries = []
    for name, (group, _) in ICONS.items():
        camel = to_camel(name)
        entries.append(
            f"  {camel}(name: '{name}', assetPath: 'assets/icons/{name}.svg', group: '{group}'),"
        )

    dart_content = f"""import 'package:design_system/theme/app_theme.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Custom 24px outline icon set (1.5 px stroke, round caps & joins, {len(ICONS)} icons).
///
/// Other packages must consume [AppIcon] & [AppIcons] and never introduce Material Icons or emoji.
enum AppIcons {{
{chr(10).join(entries)}
  ;

  const AppIcons({{
    required this.name,
    required this.assetPath,
    required this.group,
  }});

  final String name;
  final String assetPath;
  final String group;
}}

class AppIcon extends StatelessWidget {{
  const AppIcon(
    this.icon, {{
    this.size = 24,
    this.color,
    this.semanticLabel,
    super.key,
  }});

  final AppIcons icon;
  final double size;
  final Color? color;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {{
    final effectiveColor =
        color ?? IconTheme.of(context).color ?? context.colors.ink;
    return SvgPicture.asset(
      icon.assetPath,
      package: 'design_system',
      width: size,
      height: size,
      colorFilter: ColorFilter.mode(effectiveColor, BlendMode.srcIn),
      semanticsLabel: semanticLabel,
    );
  }}
}}
"""
    DART_OUT.write_text(dart_content, encoding="utf-8")
    print(f"Generated {len(ICONS)} SVG icons and {DART_OUT}")


if __name__ == "__main__":
    main()
