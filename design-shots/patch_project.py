#!/usr/bin/env python3
"""Prepare a CI checkout for the design-shots test run.

This runs ONLY inside the design_shots.yml workflow (and can be run locally on a throwaway
checkout). It never needs to be committed into the Xcode project, which keeps this fork free of
merge conflicts when upstream edits xdrip.xcodeproj or RootHomeState.swift.

What it does, all idempotent:

1. Adds the design-shots Swift files to the `xdripTests` unit-test target.
2. Relaxes ONE access modifier so the test can inject demo data into the Home state model:
       @Published private(set) var state = RootHomeState()
   becomes
       @Published var state = RootHomeState()
   (xDrip/SwiftUIViews/RootHomeState.swift). No behaviour changes.
3. With --widgets: also compiles the widget-only source files into the test target, so the real
   lock-screen widget views can be rendered. Those files are referenced, not copied.

Usage: python3 design-shots/patch_project.py [--widgets]
Fails loudly (exit 1) if an anchor in the project file or the Swift file has moved.
"""

import hashlib
import pathlib
import re
import shutil
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
PBX = ROOT / "xdrip.xcodeproj" / "project.pbxproj"
STATE = ROOT / "xDrip" / "SwiftUIViews" / "RootHomeState.swift"

TEST_TARGET = "xdripTests"
WIDGET_TARGET = "xDrip Widget Extension"

# Files that live in design-shots/ and are compiled into the test target.
SHOT_FILES = ["DesignShotsSupport.swift", "DesignShotsHomeTests.swift"]
WIDGET_SHOT_FILES = ["DesignShotsWidgetTests.swift"]

# The widget pass compiles the widget extension's whole source list into the test target, except
# the @main bundle and Live Activity presentation/attributes. Shared chart dependencies
# (including LiveActivityType) remain available. Production target sources are unchanged.
WIDGET_EXCLUDE = {
    "XDripWidgetBundle.swift",
    "XDripWidgetLiveActivity.swift",
    "LiveActivityView.swift",
    "LiveActivityViewContent.swift",
    "LiveActivityViewContentActivityFamilies.swift",
    "XDripWidgetAttributes.swift",
}

# The app's colour catalogue (colorPrimary/Secondary/Tertiary), so the widget views find their colours.
APP_ASSETS_REF = "F8AC426621ADEBD70078C348"
TEST_RESOURCES_PHASE = "4F2600333002000200000001"
TEST_DEBUG_CONFIG = "4F2600613002000200000001"  # xdripTests, Debug


def fail(message):
    print("patch_project.py: " + message, file=sys.stderr)
    sys.exit(1)


def new_id(seed):
    return hashlib.md5(("design-shots:" + seed).encode()).hexdigest()[:24].upper()


def sources_phase_id(text, target_name):
    target = re.search(
        r"\t\t\w{24} /\* " + re.escape(target_name) + r" \*/ = \{\n\t\t\tisa = PBXNativeTarget;.*?"
        r"buildPhases = \(\n(.*?)\t\t\t\);",
        text,
        re.S,
    )
    if not target:
        fail("target not found: " + target_name)
    phase = re.search(r"(\w{24}) /\* Sources \*/,", target.group(1))
    if not phase:
        fail("no Sources phase in target " + target_name)
    return phase.group(1)


def phase_files_span(text, phase_id):
    match = re.search(
        r"\t\t" + phase_id + r" /\* Sources \*/ = \{\n\t\t\tisa = PBXSourcesBuildPhase;\n"
        r"\t\t\tbuildActionMask = \d+;\n\t\t\tfiles = \(\n(.*?)\t\t\t\);",
        text,
        re.S,
    )
    if not match:
        fail("Sources phase body not found: " + phase_id)
    return match


def widget_file_refs(text):
    """name -> existing PBXFileReference id, taken from the widget extension's Sources phase."""
    body = phase_files_span(text, sources_phase_id(text, WIDGET_TARGET)).group(1)
    refs = {}
    for build_id, name in re.findall(r"\t\t\t\t(\w{24}) /\* (.+?) in Sources \*/,", body):
        line = re.search(
            r"\t\t" + build_id + r" /\* .*? in Sources \*/ = \{isa = PBXBuildFile; fileRef = (\w{24}) /\*",
            text,
        )
        if line:
            refs[name] = line.group(1)
    return refs


def add_to_test_target(text, entries):
    """entries: list of (name, file_ref_id, new_ref_path_or_None, build_seed)."""
    phase = sources_phase_id(text, TEST_TARGET)

    build_lines = []
    ref_lines = []
    phase_lines = []
    for name, ref_id, ref_path, seed in entries:
        build_id = new_id("build:" + seed)
        if build_id in text:
            continue  # already patched
        build_lines.append(
            "\t\t%s /* %s in Sources */ = {isa = PBXBuildFile; fileRef = %s /* %s */; };\n"
            % (build_id, name, ref_id, name)
        )
        phase_lines.append("\t\t\t\t%s /* %s in Sources */,\n" % (build_id, name))
        if ref_path:
            ref_lines.append(
                "\t\t%s /* %s */ = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; "
                'name = %s; path = "%s"; sourceTree = SOURCE_ROOT; };\n' % (ref_id, name, name, ref_path)
            )

    if not build_lines:
        return text

    # Phase list first (positions shift afterwards, so re-search each time).
    span = phase_files_span(text, phase)
    text = text[: span.end(1)] + "".join(phase_lines) + text[span.end(1):]

    for section, lines in (("PBXBuildFile", build_lines), ("PBXFileReference", ref_lines)):
        if not lines:
            continue
        end = re.search(r"^[ \t]*/\* End " + section + r" section \*/", text, re.M)
        if not end:
            fail("End of section not found: " + section)
        text = text[: end.start()] + "".join(lines) + text[end.start():]

    return text


def keep_only_widget_pass_sources(text, wanted):
    """Widget pass only: the widget files now define their own copies of some app types, which
    would clash with the existing tests that use the app's types. Those tests (and the Home
    harness, already rendered in the first pass) are dropped from the CI checkout's test target."""
    span = phase_files_span(text, sources_phase_id(text, TEST_TARGET))
    kept = []
    for line in span.group(1).splitlines(keepends=True):
        name = re.search(r"/\* (.+?) in Sources \*/", line)
        if name and name.group(1) in wanted:
            kept.append(line)
    return text[: span.start(1)] + "".join(kept) + text[span.end(1):]


def add_app_assets(text):
    build_id = new_id("build:resources:assets")
    if build_id in text:
        return text
    phase = re.search(
        r"\t\t" + TEST_RESOURCES_PHASE + r" /\* Resources \*/ = \{\n\t\t\tisa = PBXResourcesBuildPhase;\n"
        r"\t\t\tbuildActionMask = \d+;\n\t\t\tfiles = \(\n(.*?)\t\t\t\);",
        text,
        re.S,
    )
    if not phase:
        fail("test target Resources phase not found")
    text = text[: phase.end(1)] + "\t\t\t\t%s /* Assets.xcassets in Resources */,\n" % build_id + text[phase.end(1):]
    end = re.search(r"^[ \t]*/\* End PBXBuildFile section \*/", text, re.M)
    line = "\t\t%s /* Assets.xcassets in Resources */ = {isa = PBXBuildFile; fileRef = %s /* Assets.xcassets */; };\n" % (
        build_id,
        APP_ASSETS_REF,
    )
    return text[: end.start()] + line + text[end.start():]


def enable_asset_symbols_for_tests(text):
    """Generate Swift colour symbols (.colorPrimary ...) for the test target only, so the app and
    widget targets keep their settings and stay cached between the two passes."""
    block = re.search(
        r"\t\t" + TEST_DEBUG_CONFIG + r" /\* Debug \*/ = \{\n\t\t\tisa = XCBuildConfiguration;\n\t\t\tbuildSettings = \{\n(.*?)\t\t\t\};",
        text,
        re.S,
    )
    if not block:
        fail("xdripTests Debug configuration not found")
    if "ASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOL_EXTENSIONS" in block.group(1):
        return text
    line = "\t\t\t\tASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOL_EXTENSIONS = YES;\n"
    return text[: block.start(1)] + line + text[block.start(1):]


def strip_app_import_for_widget_pass():
    """Widget pass: the widget sources carry their own copies of app files (some declare protocol
    conformances such as Double: RawRepresentable), and a second copy visible through
    `@testable import xdrip` is a 'redundant conformance' error. Nothing in the harness needs it."""
    support = ROOT / "design-shots" / SHOT_FILES[0]
    text = support.read_text(encoding="utf-8")
    if "@testable import xdrip\n" in text:
        support.write_text(text.replace("@testable import xdrip\n", ""), encoding="utf-8")
        print("removed @testable import from " + support.name + " (CI checkout only)")


def patch_project(with_widgets):
    text = PBX.read_text(encoding="utf-8")

    entries = []
    # Widget pass: Support + widget harness only (the Home harness already ran in the first pass).
    shot_files = ([SHOT_FILES[0]] + list(WIDGET_SHOT_FILES)) if with_widgets else list(SHOT_FILES)
    for name in shot_files:
        if not (ROOT / "design-shots" / name).exists():
            fail("missing file design-shots/" + name)
        entries.append((name, new_id("ref:" + name), "design-shots/" + name, name))

    if with_widgets:
        refs = widget_file_refs(text)
        for name in sorted(refs):
            if name in WIDGET_EXCLUDE:
                continue
            # Reuse the existing file reference; only the build file entry is new.
            entries.append((name, refs[name], None, "widget:" + name))

    patched = add_to_test_target(text, entries)
    if with_widgets:
        patched = keep_only_widget_pass_sources(patched, {e[0] for e in entries})
        patched = add_app_assets(patched)
        patched = enable_asset_symbols_for_tests(patched)
        strip_app_import_for_widget_pass()

    if patched != text:
        PBX.write_text(patched, encoding="utf-8")
        print("patched " + str(PBX.relative_to(ROOT)))
    else:
        print("project already patched")

    if shutil.which("plutil"):
        subprocess.run(["plutil", "-lint", str(PBX)], check=True)


def patch_state_model():
    text = STATE.read_text(encoding="utf-8")
    old = "@Published private(set) var state = RootHomeState()"
    new = "@Published var state = RootHomeState()"
    if old in text:
        if text.count(old) != 1:
            fail("unexpected number of RootHomeStateModel.state declarations")
        STATE.write_text(text.replace(old, new), encoding="utf-8")
        print("patched " + str(STATE.relative_to(ROOT)))
    elif new in text:
        print("state model already patched")
    else:
        fail("RootHomeStateModel.state declaration not found (RootHomeState.swift changed)")


if __name__ == "__main__":
    patch_project("--widgets" in sys.argv[1:])
    patch_state_model()
