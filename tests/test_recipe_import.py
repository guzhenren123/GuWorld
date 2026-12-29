"""Verify the corrected importer against the checked-in runtime recipe data."""
import ast
import json
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


class RecipeImportTests(unittest.TestCase):
    def test_strength_wind_directions(self):
        importer = ast.parse((ROOT / "tools/import_local_starter.py").read_text(encoding="utf-8"))
        func = next(node for node in importer.body if isinstance(node, ast.FunctionDef) and node.name == "extract_recipes")
        namespace = {}
        exec(compile(ast.Module(body=[func], type_ignores=[]), "extract_recipes", "exec"), namespace)
        generated = namespace["extract_recipes"]()
        runtime = json.loads((ROOT / "content/mod/recipes_full.json").read_text(encoding="utf-8"))
        for category, recipe_id in [("reverse", "strength_qi"), ("canon_fusion", "rev_strength_qi")]:
            candidate = next(r for r in generated[category] if r["id"] == recipe_id)
            expected = next(r for r in runtime[category] if r["id"] == recipe_id)
            self.assertEqual(candidate, expected)
            self.assertEqual(sum(r["id"] == recipe_id for recipes in generated.values() if isinstance(recipes, list) for r in recipes), 1)

    def test_full_source_and_flat_consistency(self):
        importer = ast.parse((ROOT / "tools/import_local_starter.py").read_text(encoding="utf-8"))
        func = next(node for node in importer.body if isinstance(node, ast.FunctionDef) and node.name == "extract_recipes")
        namespace = {}
        exec(compile(ast.Module(body=[func], type_ignores=[]), "extract_recipes", "exec"), namespace)
        generated = namespace["extract_recipes"]()
        runtime = json.loads((ROOT / "content/mod/recipes_full.json").read_text(encoding="utf-8"))
        flat = json.loads((ROOT / "content/mod/recipes.json").read_text(encoding="utf-8"))
        for cat in ("weapon_upgrade", "relic", "aptitude", "canon_fusion", "liquor", "reverse"):
            self.assertEqual(generated[cat], runtime[cat], f"Mismatch in {cat}")
        expected_flat = runtime["canon_fusion"] + runtime["relic"] + runtime["aptitude"] + runtime["liquor"]
        self.assertEqual(flat, expected_flat)
        self.assertFalse(any(r["id"] == "strength_qi" for r in flat))
        for text_src in (json.dumps(runtime, ensure_ascii=False), json.dumps(flat, ensure_ascii=False)):
            for banned in ("成色", "灵品", "极品", "异变", "血道+15 心得"):
                self.assertNotIn(banned, text_src)


if __name__ == "__main__":
    unittest.main()
