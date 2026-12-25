#!/usr/bin/env python3
"""Genera source.json (formato AltStore, compatible con Feather) para una release.

Variables de entorno: REPO, TAG, RUN_NUMBER, BUNDLE_ID, IPA, NOTES_FILE, OUT
"""
import datetime
import json
import os
import pathlib

repo = os.environ["REPO"]
tag = os.environ["TAG"]
run = os.environ["RUN_NUMBER"]
bundle = os.environ["BUNDLE_ID"]
ipa = pathlib.Path(os.environ["IPA"])
notes = pathlib.Path(os.environ["NOTES_FILE"]).read_text().strip()
out = pathlib.Path(os.environ["OUT"])

base = f"https://github.com/{repo}/releases"
download = f"{base}/download/{tag}/{ipa.name}"
icon = f"{base}/latest/download/icon.png"
version = f"1.0.{run}"
date = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%d")
size = ipa.stat().st_size
tint = "54C4D2"

app = {
    "name": "Clean Teeth",
    "bundleIdentifier": bundle,
    "developerName": repo.split("/")[0],
    "subtitle": "Temporizador de cepillado",
    "localizedDescription": "Temporizador de cepillado con zonas, caras, Salud, recordatorios, widget y Live Activity.",
    "iconURL": icon,
    "tintColor": tint,
    "screenshotURLs": [],
    "versions": [{
        "version": version,
        "buildVersion": run,
        "date": date,
        "localizedDescription": notes,
        "downloadURL": download,
        "size": size,
        "minOSVersion": "16.2",
    }],
    # Campos antiguos, por compatibilidad con gestores que no leen "versions".
    "version": version,
    "versionDate": date,
    "versionDescription": notes,
    "downloadURL": download,
    "size": size,
}

source = {
    "name": "Clean Teeth Plus",
    "identifier": f"{bundle}.source",
    "subtitle": "Mis apps personales",
    "description": "Repositorio de Clean Teeth Plus: siempre la última compilación.",
    "iconURL": icon,
    "website": f"https://github.com/{repo}",
    "tintColor": tint,
    "apps": [app],
    "news": [],
}
out.write_text(json.dumps(source, indent=2, ensure_ascii=False) + "\n")
print(out)
