#!/usr/bin/env python3
"""Buat dan tanda tangani tiga shortcut Renzo.

Pakai: scripts/buat-shortcut.py <folder-hasil>
Butuh macOS 27 yang masuk iCloud. Setelah dibuat, file dibagikan lewat link iCloud.
"""
import plistlib
import subprocess
import sys
import tempfile
import uuid
from pathlib import Path

# Bundle ID dari App Store Indonesia, 2026-12-22.
APPS = [
    ("com.bca.mybca.omni", "myBCA"),
    ("com.bca.bcamobile", "BCA mobile"),
    ("id.bmri.livin", "Livin' by Mandiri"),
    ("id.co.bri.newbrimobile", "BRImo"),
    ("id.bni.wondr", "wondr by BNI"),
    ("co.id.bankbsi.superapp", "BYOND by BSI"),
    ("com.cimbniaga.CIMB", "OCTO"),
    ("net.myinfosys.PermataMobileX", "Permata ME"),
    ("com.dbank.mobile", "D-Bank PRO"),
    ("com.jago.digitalBanking", "Jago"),
    ("id.co.bankbkemobile.digitalbank", "SeaBank"),
    ("com.bcadigital.blu", "blu"),
    ("com.btpn.jenius.dc", "Jenius"),
    ("com.bank.neo", "neobank"),
    ("com.allo.allobank", "Allo Bank"),
    ("id.co.bankfama.app", "Superbank"),
    ("com.krom.ios", "Krom"),
    ("com.go-jek.gopay", "GoPay"),
    ("com.go-jek.ios", "Gojek"),
    ("ovo.id", "OVO"),
    ("id.dana.app", "DANA"),
    ("com.shopeepay.id", "ShopeePay"),
    ("com.beeasy.shopee.id", "Shopee"),
    ("com.telkomsel.wallet", "LinkAja"),
    ("com.ada.astrapay", "AstraPay"),
]
# Team ID asli tidak diketahui; iOS mencocokkan app lewat bundle ID.
TEAM = "0000000000"


# Gambar app tidak bisa ditanam di ikon shortcut, hanya warna (255 = gelap) dan glyph.
RENZO = "com.evorastudio.renzo"


def teks(*properti):
    """Properti berurutan dari notifikasi, misalnya App lalu Bundle Identifier."""
    return {
        "Value": {
            "string": "\ufffc",
            "attachmentsByRange": {
                "{0, 1}": {
                    "Type": "TriggerOutput",
                    "TriggerIdentifier": "WFNotificationTrigger",
                    "Aggrandizements": [
                        {"Type": "WFPropertyVariableAggrandizement", "PropertyName": p} for p in properti
                    ],
                }
            },
        },
        "WFSerializationType": "WFTextTokenString",
    }


def aksi_renzo(intent, **parameter):
    return {
        "WFWorkflowActionIdentifier": f"{RENZO}.{intent}",
        "WFWorkflowActionParameters": {
            "AppIntentDescriptor": {
                "BundleIdentifier": RENZO,
                "Name": "Renzo",
                "TeamIdentifier": TEAM,
                "AppIntentIdentifier": intent,
            },
            **parameter,
        },
    }


def pemicu(apps):
    return {
        "WFTriggerIdentifier": "WFNotificationTrigger",
        "WFTriggerUUID": str(uuid.uuid4()).upper(),
        "WFTriggerSerializedParameters": {
            "SelectedApps": [{"BundleIdentifier": b, "Name": n, "TeamIdentifier": TEAM} for b, n in apps]
        },
    }


def shortcut(aksi, pemicu=()):
    return {
        "WFWorkflowActions": aksi,
        "WFWorkflowTriggers": list(pemicu),
        "WFWorkflowClientVersion": "5114.0.8.3",
        "WFWorkflowMinimumClientVersion": 900,
        "WFWorkflowMinimumClientVersionString": "900",
        "WFWorkflowHasShortcutInputVariables": bool(pemicu),
        "WFWorkflowHasOutputFallback": False,
        "WFWorkflowIcon": {"WFWorkflowIconGlyphNumber": 61440, "WFWorkflowIconStartColor": 255},
        "WFWorkflowImportQuestions": [],
        "WFWorkflowInputContentItemClasses": [],
        "WFWorkflowOutputContentItemClasses": [],
        "WFQuickActionSurfaces": [],
        "WFWorkflowTypes": [],
    }


def semua():
    catat = aksi_renzo(
        "CatatNotifikasiIntent",
        judul=teks("Title"),
        isi=teks("Body"),
        namaApp=teks("App"),
        idApp=teks("App", "Bundle Identifier"),
        # Waktu notifikasi tiba; Current Date akan terlambat bila run-nya mengantre.
        diterima=teks("Date"),
    )
    return {
        "Catat Renzo": shortcut([catat], [pemicu(APPS)]),
        "Catat Renzo Lain": shortcut([catat], [pemicu([])]),
        "Baca Layar Renzo": baca_layar(),
    }


def lampiran(**nilai):
    return {"Value": nilai, "WFSerializationType": "WFTextTokenAttachment"}


def baca_layar():
    """Gambar dari Share Sheet dipakai langsung; tanpa gambar (Back Tap), layar dipotret dulu."""
    grup, hasil, potret = (str(uuid.uuid4()).upper() for _ in range(3))
    masukan = lampiran(Type="ExtensionInput")

    def aksi(nama, **parameter):
        return {"WFWorkflowActionIdentifier": f"is.workflow.actions.{nama}", "WFWorkflowActionParameters": parameter}

    def cabang(mode, **parameter):
        return aksi("conditional", GroupingIdentifier=grup, WFControlFlowMode=mode, **parameter)

    isi = shortcut(
        [
            # 100 = "has any value"
            cabang(0, WFCondition=100, WFInput={"Type": "Variable", "Variable": masukan}),
            aksi("getvariable", WFVariable=masukan),
            cabang(1),
            aksi("takescreenshot", UUID=potret),
            cabang(2, UUID=hasil),
            aksi_renzo("BacaScreenshotIntent", gambar=lampiran(Type="ActionOutput", OutputUUID=hasil, OutputName="If Result")),
        ]
    )
    isi["WFWorkflowTypes"] = ["ActionExtension"]
    isi["WFWorkflowInputContentItemClasses"] = ["WFImageContentItem"]
    isi["WFWorkflowHasShortcutInputVariables"] = True
    return isi


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    hasil = Path(sys.argv[1])
    hasil.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as d:
        for nama, isi in semua().items():
            mentah = Path(d) / "mentah.shortcut"
            mentah.write_bytes(plistlib.dumps(isi, fmt=plistlib.FMT_BINARY))
            tujuan = hasil / f"{nama}.shortcut"
            subprocess.run(
                ["shortcuts", "sign", "--mode", "anyone", "--input", mentah, "--output", tujuan],
                check=True,
            )
            print(tujuan)


main()
