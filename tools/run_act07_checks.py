"""ACT07 regression runner: includes all 34 prior suites + 3 new CRT5 suites (37 total)."""
import run_act06_checks

runner = run_act06_checks.runner
runner.ARTIFACT_BASE = runner.PROJECT / "artifacts/leba_act07_crt5"
runner.SUITES += ("act07_crt5_actions", "act07_crt5_world", "act07_flow")
runner.FROZEN_FILES += (
    "tools/run_act07_checks.py",
    "tools/prepare_act07_crt5.py",
    "tools/import_act07_assets.py",
    "tools/convert_act07_crt5.gd",
    "tools/bootstrap_act07_ui.gd",
)

if __name__ == "__main__":
    raise SystemExit(runner.main())
