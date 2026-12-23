"""Verify iPhone Duo foldable bridge, Liquid Glass platform view, and GLSL shader wiring."""

from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[1]
RUNNER = ROOT / "ios/Runner"
PBXPROJ = ROOT / "ios/Runner.xcodeproj/project.pbxproj"
PUBSPEC = ROOT / "pubspec.yaml"
SHADER = ROOT / "shaders/liquid_glass.frag"


class IOSDuoLiquidGlassTest(unittest.TestCase):
    def test_xcode_project_registers_duo_and_liquid_glass_sources(self):
        project = PBXPROJ.read_text(encoding="utf-8")
        for filename in (
            "FoldableDisplayHandler.swift",
            "LiquidGlassPlatformView.swift",
        ):
            self.assertTrue((RUNNER / filename).is_file(), f"Missing {filename}")
            self.assertIn(f"/* {filename} in Sources */", project)
            self.assertIn(f"path = {filename};", project)

    def test_app_delegate_registers_foldable_and_glass_plugins(self):
        delegate = (RUNNER / "AppDelegate.swift").read_text(encoding="utf-8")
        self.assertIn("LiquidGlassPlatformViewFactory.register(registrar:", delegate)
        self.assertIn("FoldableDisplayHandler(", delegate)
        self.assertIn("resetBaseline()", delegate)

    def test_swift_availability_guards_preserve_ios15_deployment(self):
        foldable = (RUNNER / "FoldableDisplayHandler.swift").read_text(encoding="utf-8")
        self.assertIn("#available(iOS 27.1, *)", foldable)
        self.assertIn("reservedRegions(", foldable)
        self.assertIn("#available(iOS 26.0, *)", foldable)

        glass = (RUNNER / "LiquidGlassPlatformView.swift").read_text(encoding="utf-8")
        self.assertIn("#available(iOS 26.0, *)", glass)
        self.assertIn("UIGlassEffect(", glass)
        self.assertIn("cornerConfiguration", glass)
        self.assertIn("UIBlurEffect(", glass)

    def test_liquid_glass_shader_follows_impeller_image_filter_contract(self):
        pubspec = PUBSPEC.read_text(encoding="utf-8")
        self.assertIn("shaders/liquid_glass.frag", pubspec)

        shader = SHADER.read_text(encoding="utf-8")
        self.assertIn("#version 460 core", shader)
        self.assertIn("#include <flutter/runtime_effect.glsl>", shader)
        self.assertIn("uniform vec2 uSize;", shader)
        self.assertIn("uniform sampler2D uTexture;", shader)
        self.assertIn("#ifdef IMPELLER_TARGET_OPENGLES", shader)
        # uSize must be the very first uniform for ImageFilter.shader.
        first_uniform = next(
            line.strip()
            for line in shader.splitlines()
            if line.strip().startswith("uniform ")
        )
        self.assertTrue(
            first_uniform.startswith("uniform vec2 uSize;"),
            f"Unexpected first uniform: {first_uniform}",
        )


if __name__ == "__main__":
    unittest.main()
