#!/usr/bin/env python3
"""Buat dan tanda tangani dua shortcut Renzo.

Pakai: scripts/buat-shortcut.py <folder-hasil>
Butuh macOS 27 yang masuk iCloud. Setelah dibuat, file dibagikan lewat link iCloud.
"""
import plistlib
import subprocess
import sys
import tempfile
import uuid
from pathlib import Path

# Team ID asli tidak ditaruh di repo publik; aksi Renzo dikenali lewat bundle ID.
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


def pemicu():
    # Tanpa daftar app: iOS mengganti app dari berkas impor dengan app lain, jadi user memilih sendiri.
    return {
        "WFTriggerIdentifier": "WFNotificationTrigger",
        "WFTriggerUUID": str(uuid.uuid4()).upper(),
        "WFTriggerSerializedParameters": {"SelectedApps": []},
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


def catat_renzo():
    """Catat notifikasi; bila aksinya membalas id, potret layar supaya nama toko bisa dilengkapi."""
    grup, catat, potret = (str(uuid.uuid4()).upper() for _ in range(3))
    balikan = dict(Type="ActionOutput", OutputUUID=catat, OutputName="Catat notifikasi, cek layar")
    pertama = aksi_renzo(
        "CatatNotifikasiLayarIntent",
        UUID=catat,
        judul=teks("Title"),
        isi=teks("Body"),
        namaApp=teks("App"),
        idApp=teks("App", "Bundle Identifier"),
        # Waktu notifikasi tiba; Current Date akan terlambat bila run-nya mengantre.
        diterima=teks("Date"),
    )

    def cabang(mode, **parameter):
        return aksi("conditional", GroupingIdentifier=grup, WFControlFlowMode=mode, **parameter)

    return [
        pertama,
        # 99 = "contains". Id selalu memuat "-"; "has any value" tidak pasti menolak teks kosong.
        cabang(0, WFCondition=99, WFConditionalActionString="-", WFInput={"Type": "Variable", "Variable": lampiran(**balikan)}),
        # Jeda di sini, bukan di app, supaya bisa diubah tanpa memperbarui app.
        aksi("delay", WFDelayTime=2),
        aksi("takescreenshot", UUID=potret),
        aksi_renzo(
            "LengkapiNamaIntent",
            id={
                "Value": {"string": "\ufffc", "attachmentsByRange": {"{0, 1}": balikan}},
                "WFSerializationType": "WFTextTokenString",
            },
            gambar=lampiran(Type="ActionOutput", OutputUUID=potret, OutputName="Screenshot"),
        ),
        cabang(2),
    ]


def aksi(nama, **parameter):
    return {"WFWorkflowActionIdentifier": f"is.workflow.actions.{nama}", "WFWorkflowActionParameters": parameter}


def semua():
    return {
        "Catat Renzo": shortcut(catat_renzo(), [pemicu()]),
        "Baca Layar Renzo": baca_layar(),
    }


def lampiran(**nilai):
    return {"Value": nilai, "WFSerializationType": "WFTextTokenAttachment"}


def baca_layar():
    """Gambar dari Share Sheet dipakai langsung; tanpa gambar (Back Tap), layar dipotret dulu."""
    grup, hasil, potret = (str(uuid.uuid4()).upper() for _ in range(3))
    masukan = lampiran(Type="ExtensionInput")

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
