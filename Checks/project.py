"""Offline project-graph checks. These do not invoke Xcode or type-check Swift."""

import json
import plistlib
import re
import unittest
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PROJECT = ROOT / "SpaceField.xcodeproj"
APP, UNIT, UI = "SpaceField", "SpaceFieldTests", "SpaceFieldUITests"


def read_project():
    """Parse the OpenStep plist subset used by this project, rejecting duplicate keys."""
    source = (PROJECT / "project.pbxproj").read_text(encoding="utf-8")
    pattern = r'\s+|//[^\n]*|/\*.*?\*/|"(?:[^"\\]|\\.)*"|[a-zA-Z0-9_./]+|.'
    tokens = [s for s in re.findall(pattern, source, re.S)
              if not s.isspace() and not s.startswith(("//", "/*"))]
    tokens.reverse()

    def expect(value):
        token = tokens.pop()
        if token != value:
            raise ValueError(f"Expected {value}, found {token}")

    def parse():
        token = tokens.pop()
        if token == "{":
            result = {}
            while tokens[-1] != "}":
                key = parse()
                if key in result:
                    raise ValueError(f"Duplicate key {key}")
                expect("=")
                result[key] = parse()
                expect(";")
            expect("}")
            return result
        if token == "(":
            items = []
            while tokens[-1] != ")":
                items.append(parse())
                if tokens[-1] != ")":
                    expect(",")
            expect(")")
            return items
        if token.startswith('"'):
            return json.loads(token)
        if not re.fullmatch(r"[a-zA-Z0-9_./]+", token):
            raise ValueError(f"Unexpected token {token}")
        return token

    root = parse()
    if tokens:
        raise ValueError("Trailing project data")
    return root


class ProjectChecks(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        document = read_project()
        cls.objects = document["objects"]
        cls.project = cls.objects[document["rootObject"]]
        cls.targets = {cls.objects[t]["name"]: t for t in cls.project["targets"]}
        cls.files = {}

        def visit(identifier, directory):
            item = cls.objects[identifier]
            path = directory / item.get("path", "")
            if item["isa"] == "PBXGroup":
                for child in item["children"]:
                    visit(child, path)
            else:
                cls.files[identifier] = path

        visit(cls.project["mainGroup"], Path())

    def phase(self, target, kind):
        phases = [self.objects[p] for p in self.objects[self.targets[target]]["buildPhases"]]
        phase, = [p for p in phases if p["isa"] == f"PBX{kind}BuildPhase"]
        return [self.files[self.objects[b]["fileRef"]] for b in phase["files"]]

    def settings(self, item):
        configs = self.objects[item["buildConfigurationList"]]["buildConfigurations"]
        result = {self.objects[c]["name"]: self.objects[c]["buildSettings"] for c in configs}
        self.assertCountEqual(result, ["Debug", "Release"])
        return result

    def test_project_references(self):
        self.assertEqual(self.project["isa"], "PBXProject")
        self.assertCountEqual(self.targets, [APP, UNIT, UI])
        for identifier, item in self.objects.items():
            self.assertRegex(identifier, r"^[A-F0-9]{24}$")
            self.assertNotIn(item["isa"], {"PBXShellScriptBuildPhase", "XCRemoteSwiftPackageReference"})
            if item["isa"] == "PBXFileReference":
                self.assertIn(identifier, self.files)
        references = set(re.findall(r'"([A-F0-9]{24})"', json.dumps(self.objects)))
        self.assertFalse(references - self.objects.keys())

    def test_source_membership_and_unique_object_names(self):
        for target, directory in [(APP, "App"), (UNIT, UNIT), (UI, UI)]:
            with self.subTest(target=target):
                expected = [p.relative_to(ROOT) for p in (ROOT / directory).rglob("*")
                            if p.suffix in (".swift", ".c")]
                sources = self.phase(target, "Sources")
                self.assertTrue(expected)
                self.assertCountEqual(sources, expected)
                self.assertEqual(len(sources), len({p.stem.lower() for p in sources}))

    def test_resources_bridge_and_sqlite(self):
        resources = [Path("App/PrivacyInfo.xcprivacy"), Path("App/Storage/Schema.sql")]
        self.assertCountEqual(self.phase(APP, "Resources"), resources)
        self.assertEqual(self.phase(APP, "Frameworks"), [Path("usr/lib/libsqlite3.tbd")])
        for path in resources + [Path("App/Geometry/Geometry.h")]:
            self.assertTrue((ROOT / path).is_file(), str(path))
        manifest = plistlib.loads((ROOT / resources[0]).read_bytes())
        self.assertIs(manifest["NSPrivacyTracking"], False)
        self.assertEqual(manifest["NSPrivacyCollectedDataTypes"], [])

    def test_target_settings(self):
        defaults = self.settings(self.project)
        self.assertEqual(defaults["Debug"]["ENABLE_TESTABILITY"], "YES")
        for name, key in self.targets.items():
            for config, overrides in self.settings(self.objects[key]).items():
                settings = {**defaults[config], **overrides}
                self.assertEqual(settings["CODE_SIGNING_ALLOWED"], "NO")
                self.assertNotIn("DEVELOPMENT_TEAM", settings)
                self.assertEqual(settings["IPHONEOS_DEPLOYMENT_TARGET"], "17.0")
                self.assertEqual(settings["GENERATE_INFOPLIST_FILE"], "YES")
                if name == APP:
                    self.assertEqual(settings["SWIFT_OBJC_BRIDGING_HEADER"], "App/Geometry/Geometry.h")
                elif name == UNIT:
                    self.assertEqual(settings["TEST_HOST"], "$(BUILT_PRODUCTS_DIR)/SpaceField.app/SpaceField")
                    self.assertEqual(settings["BUNDLE_LOADER"], "$(TEST_HOST)")
                else:
                    self.assertEqual(settings["TEST_TARGET_NAME"], APP)

    def test_host_dependencies(self):
        for name in (UNIT, UI):
            dependency, = self.objects[self.targets[name]]["dependencies"]
            link = self.objects[dependency]
            self.assertEqual(link["target"], self.targets[APP])
            self.assertEqual(self.objects[link["targetProxy"]]["remoteGlobalIDString"], self.targets[APP])

    def test_shared_scheme(self):
        scheme = ET.parse(PROJECT / "xcshareddata/xcschemes/SpaceField.xcscheme")
        for ref in scheme.findall(".//BuildableReference"):
            key = self.targets[ref.get("BlueprintName")]
            self.assertEqual(ref.get("BlueprintIdentifier"), key)
            self.assertEqual(ref.get("ReferencedContainer"), "container:SpaceField.xcodeproj")
            product = self.files[self.objects[key]["productReference"]]
            self.assertEqual(ref.get("BuildableName"), product.name)
        entries = scheme.findall(".//BuildActionEntry[@buildForTesting='YES']/BuildableReference")
        self.assertCountEqual([ref.get("BlueprintName") for ref in entries], [APP, UNIT, UI])
        tests = scheme.findall("TestAction/Testables/TestableReference[@skipped='NO']/BuildableReference")
        self.assertCountEqual([ref.get("BlueprintName") for ref in tests], [UNIT, UI])
        self.assertEqual(scheme.find("LaunchAction//BuildableReference").get("BlueprintName"), APP)


if __name__ == "__main__":
    unittest.main(verbosity=2)
