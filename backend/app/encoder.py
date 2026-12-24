from __future__ import annotations

from dataclasses import dataclass
from typing import Literal

import barcode
from barcode.errors import BarcodeError
import qrcode

SupportedCodeType = Literal["auto", "qr", "ean13", "code128", "code39"]


@dataclass(frozen=True)
class EncodedPayload:
    resolved_format: Literal["qr", "barcode"]
    symbology: Literal["qr", "ean13", "code128", "code39"]
    matrix_size: int
    bits: str
    normalized_value: str


STORE_PRESETS: dict[str, dict[str, str]] = {
    "lidl": {
        "name": "Lidl Plus",
        "default_type": "qr",
        "color": "#0050AA",
        "hint": "QR-код карты Lidl Plus (обычно начинается с номера клиента/URL)",
    },
    "rimi": {
        "name": "Mans Rimi",
        "default_type": "auto",
        "color": "#D51317",
        "hint": "Штрихкод EAN-13 / Code 128 или QR-код из приложения Mans Rimi",
    },
    "maxima": {
        "name": "Maxima",
        "default_type": "auto",
        "color": "#E30613",
        "hint": "Карта Paldies / Ačiū / Aitäh (EAN-13, Code 128 или QR)",
    },
    "iki": {
        "name": "IKI",
        "default_type": "auto",
        "color": "#009639",
        "hint": "Карта IKI (EAN-13 / Code 128 или QR)",
    },
    "narvesen": {
        "name": "Narvesen",
        "default_type": "qr",
        "color": "#003882",
        "hint": "QR или штрихкод из приложения Narvesen",
    },
    "custom": {
        "name": "Other Card",
        "default_type": "auto",
        "color": "#1E293B",
        "hint": "Любая карта лояльности, пропуск или билет",
    },
}


def _ean13_checksum_valid(digits: str) -> bool:
    if len(digits) != 13 or not digits.isdigit():
        return False
    total = sum(int(ch) * (1 if idx % 2 == 0 else 3) for idx, ch in enumerate(digits[:12]))
    expected = (10 - (total % 10)) % 10
    return int(digits[12]) == expected


def _encode_qr(value: str) -> EncodedPayload:
    qr = qrcode.QRCode(
        version=None,
        error_correction=qrcode.constants.ERROR_CORRECT_M,
        box_size=1,
        border=0,
    )
    qr.add_data(value)
    qr.make(fit=True)
    matrix = qr.get_matrix()
    size = len(matrix)
    bits = "".join("1" if cell else "0" for row in matrix for cell in row)
    return EncodedPayload(
        resolved_format="qr",
        symbology="qr",
        matrix_size=size,
        bits=bits,
        normalized_value=value,
    )


def _encode_1d(symbology: Literal["ean13", "code128", "code39"], value: str) -> EncodedPayload:
    try:
        if symbology == "ean13":
            if len(value) == 13 and not _ean13_checksum_valid(value):
                raise ValueError("Неверная контрольная сумма EAN-13 (13-я цифра)")
            cls = barcode.get_barcode_class("ean13")
            instance = cls(value)
            normalized = instance.get_fullcode()
        elif symbology == "code128":
            cls = barcode.get_barcode_class("code128")
            instance = cls(value)
            normalized = value
        elif symbology == "code39":
            cls = barcode.get_barcode_class("code39")
            instance = cls(value.upper(), add_checksum=False)
            normalized = value.upper()
        else:
            raise ValueError(f"Unsupported symbology: {symbology}")

        lines = instance.build()
        bits = "".join(lines)
        if not bits or set(bits) - {"0", "1"}:
            raise ValueError("Failed to generate barcode bit pattern")
        return EncodedPayload(
            resolved_format="barcode",
            symbology=symbology,
            matrix_size=len(bits),
            bits=bits,
            normalized_value=normalized,
        )
    except BarcodeError as exc:
        raise ValueError(str(exc)) from exc


def encode_loyalty_code(
    value: str,
    requested_type: str = "auto",
    store_id: str = "custom",
) -> EncodedPayload:
    clean = value.strip()
    if not clean:
        raise ValueError("Код карты не может быть пустым")
    if len(clean) > 512:
        raise ValueError("Слишком длинное значение кода (максимум 512 символов)")

    req = (requested_type or "auto").lower()
    if req not in {"auto", "qr", "ean13", "code128", "code39"}:
        raise ValueError(f"Неподдерживаемый тип кода: {requested_type}")

    if req == "qr":
        return _encode_qr(clean)
    if req == "ean13":
        return _encode_1d("ean13", clean)
    if req == "code128":
        return _encode_1d("code128", clean)
    if req == "code39":
        return _encode_1d("code39", clean)

    # Smart auto-detection:
    # 1) URLs, long strings, or stores like Lidl Plus that default to QR -> QR
    preset_default = STORE_PRESETS.get(store_id, {}).get("default_type", "auto")
    if preset_default == "qr" and not (clean.isdigit() and len(clean) in (12, 13)):
        return _encode_qr(clean)

    if clean.isdigit():
        if len(clean) == 13 and _ean13_checksum_valid(clean):
            return _encode_1d("ean13", clean)
        if len(clean) == 12:
            return _encode_1d("ean13", clean)
        if 4 <= len(clean) <= 24:
            return _encode_1d("code128", clean)

    # Alphanumeric short/medium codes -> Code128 if compact ASCII, else QR
    if clean.isascii() and len(clean) <= 20 and "://" not in clean and " " not in clean:
        return _encode_1d("code128", clean)

    return _encode_qr(clean)
