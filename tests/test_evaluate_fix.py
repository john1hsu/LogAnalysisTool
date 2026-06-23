import importlib.util
import unittest
from pathlib import Path


SCRIPT_PATH = Path(__file__).resolve().parents[1] / "scripts" / "evaluate-fix.py"
SPEC = importlib.util.spec_from_file_location("evaluate_fix", SCRIPT_PATH)
evaluate_fix = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(evaluate_fix)


class EvaluateFixTest(unittest.TestCase):
    def test_extract_json_prefers_json_fence(self):
        raw = 'preamble\n```json\n{"confidence": 0.8}\n```\n```apex\nclass Foo {}\n```'

        self.assertEqual(evaluate_fix.extract_json(raw), '{"confidence": 0.8}')

    def test_normalize_evaluation_clamps_confidence_and_lists(self):
        normalized = evaluate_fix.normalize_evaluation(
            {
                "likely_fixes_issue": True,
                "confidence": "1.2",
                "reasoning": "  Fix matches stack trace. ",
                "risks": "No deploy validation.",
                "missing_tests": [" reproduction test ", ""],
                "recommended_action": "",
            }
        )

        self.assertTrue(normalized["likely_fixes_issue"])
        self.assertEqual(normalized["confidence"], 1.0)
        self.assertEqual(normalized["reasoning"], "Fix matches stack trace.")
        self.assertEqual(normalized["risks"], ["No deploy validation."])
        self.assertEqual(normalized["missing_tests"], ["reproduction test"])
        self.assertEqual(normalized["recommended_action"], "open_pr")

    def test_confidence_label_requires_likely_fix_and_threshold(self):
        self.assertEqual(
            evaluate_fix.confidence_label({"likely_fixes_issue": True, "confidence": 0.70}),
            "ai-likely-fix",
        )
        self.assertEqual(
            evaluate_fix.confidence_label({"likely_fixes_issue": False, "confidence": 0.95}),
            "ai-low-confidence",
        )
        self.assertEqual(
            evaluate_fix.confidence_label({"likely_fixes_issue": True, "confidence": 0.69}),
            "ai-low-confidence",
        )

    def test_fallback_evaluation_is_low_confidence_open_pr(self):
        fallback = evaluate_fix.fallback_evaluation(RuntimeError("bad json"))

        self.assertFalse(fallback["likely_fixes_issue"])
        self.assertEqual(fallback["confidence"], 0.0)
        self.assertEqual(fallback["recommended_action"], "open_pr")
        self.assertIn("bad json", fallback["reasoning"])

    def test_format_markdown_contains_reviewer_summary(self):
        markdown = evaluate_fix.format_markdown(
            {
                "likely_fixes_issue": True,
                "confidence": 0.82,
                "reasoning": "The guard prevents the null dereference.",
                "risks": [],
                "missing_tests": ["Add a null input Apex test."],
                "recommended_action": "open_pr",
            }
        )

        self.assertIn("## AI Evaluation", markdown)
        self.assertIn("**Likely fixes issue:** Yes", markdown)
        self.assertIn("**Confidence:** 82%", markdown)
        self.assertIn("- None identified.", markdown)
        self.assertIn("- Add a null input Apex test.", markdown)


if __name__ == "__main__":
    unittest.main()
