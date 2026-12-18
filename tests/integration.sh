#!/usr/bin/env bash
# Disposable host project. Only the add-on and test harness are copied in.
set -eu
cd "$(dirname "$0")/.."
host=$(mktemp -d "${TMPDIR:-/tmp}/mumblish-host.XXXXXXXX")
trap 'rm -rf "$host"' EXIT
mkdir "$host/addons"
cp -R addons/mumblish "$host/addons/"
echo 'config_version=5' > "$host/project.godot"
godot --headless --path "$host" --import
mkdir "$host/addons/check"
cp tests/editor.gd "$host/addons/check/"
cat > "$host/addons/check/plugin.cfg" <<'CFG'
[plugin]
name="Check"
description="Mumblish integration tests"
author="Mumblish"
version="1"
script="editor.gd"
CFG
cat >> "$host/project.godot" <<'CFG'
[editor_plugins]
enabled=PackedStringArray("res://addons/check/plugin.cfg")
CFG
timeout 90 godot --headless --path "$host" --editor
rm -r "$host/addons/check"
cp tests/host.gd "$host/"
cat > "$host/project.godot" <<'CFG'
config_version=5
[application]
config/name="Mumblish test host"
run/main_scene="res://host.tscn"
CFG
cat > "$host/host.tscn" <<'SCENE'
[gd_scene format=3]
[ext_resource type="Script" path="res://host.gd" id="1"]
[node name="Host" type="Node3D"]
script = ExtResource("1")
SCENE
cp export_presets.cfg "$host/"
godot --headless --path "$host" --import
timeout 15 godot --headless --path "$host"
godot --headless --path "$host" --export-pack Linux "$host/host.pck"
timeout 15 godot --headless --main-pack "$host/host.pck"
