"""ACT08 regression runner: includes all 37 prior suites + 3 new extra-systems/cheats/UI suites (40 total)."""
import run_act07_checks

runner = run_act07_checks.runner
runner.ARTIFACT_BASE = runner.PROJECT / "artifacts/leba_act08_systems"
runner.SUITES += ("act08_systems", "act08_cheats_and_crt5", "act08_ui")
runner.FROZEN_FILES += (
    "tools/run_act08_checks.py",
    "tools/import_act08_ui.py",
    "tools/build_act08_ui.gd",
    "data/extra_systems_catalog.json",
)

if __name__ == "__main__":
    raise SystemExit(runner.main())
