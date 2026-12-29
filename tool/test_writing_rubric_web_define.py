"""Offline canonical Writing build gate; stub SDK commands, never call a provider."""
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parent.parent
GATE = ROOT / "tool/writing_rubric_web_define.sh"
BUILD = ROOT / "tool/vercel_build.sh"
CANONICAL = {
    "VERCEL_ENV": "production",
    "VERCEL_TARGET_ENV": "production",
    "VERCEL_GIT_REPO_ID": "1355679284",
    "VERCEL_GIT_COMMIT_REF": "main",
    "VERCEL_PROJECT_PRODUCTION_URL": "studydeck-ai-omega.vercel.app",
}
OPT_IN = "ENABLE_WRITING_RUBRIC"
FALSE = "--dart-define=ENABLE_WRITING_RUBRIC=false"
TRUE = "--dart-define=ENABLE_WRITING_RUBRIC=true"


def gate(values):
    return subprocess.run(
        ["bash", str(GATE)], env={"PATH": os.environ["PATH"], **values},
        capture_output=True, check=True, text=True
    ).stdout.strip()


class WritingRubricWebDefine(unittest.TestCase):
    def test_default_and_non_exact_opt_in_are_false(self):
        self.assertEqual(gate({}), FALSE)
        self.assertEqual(gate(CANONICAL), FALSE)
        for value in ["", "false", "TRUE", "1", "true ", " true"]:
            with self.subTest(value=value):
                self.assertEqual(gate({**CANONICAL, OPT_IN: value}), FALSE)

    def test_exact_canonical_production_main_opt_in(self):
        self.assertEqual(gate({**CANONICAL, OPT_IN: "true"}), TRUE)

    def test_each_canonical_boundary_is_required(self):
        bad_values = {
            "VERCEL_ENV": "preview",
            "VERCEL_TARGET_ENV": "preview",
            "VERCEL_GIT_REPO_ID": "999999",
            "VERCEL_GIT_COMMIT_REF": "feature/writing-qa",
            "VERCEL_PROJECT_PRODUCTION_URL": "other-project.vercel.app",
        }
        for key, value in bad_values.items():
            with self.subTest(key=key, kind="wrong"):
                self.assertEqual(
                    gate({**CANONICAL, OPT_IN: "true", key: value}), FALSE)
            with self.subTest(key=key, kind="missing"):
                missing = {**CANONICAL, OPT_IN: "true"}
                del missing[key]
                self.assertEqual(gate(missing), FALSE)

    def test_release_build_invokes_gate_with_single_define(self):
        # Execute the exact real build wrapper and gate scripts in a disposable
        # directory. Stub git, Flutter and the newly separate PDF packaging
        # side effect only. Real packaging/integrity is exercised in the
        # dedicated browser-integration workflow; this test stays offline.
        for flag, expected in [(None, FALSE), ("true", TRUE)]:
            with self.subTest(flag=flag), tempfile.TemporaryDirectory() as raw:
                directory = Path(raw)
                tool_dir = directory / "tool"
                tool_dir.mkdir()
                local_build = tool_dir / BUILD.name
                local_build.write_bytes(BUILD.read_bytes())
                for gate_script in (ROOT / "tool").glob("*_web_define.sh"):
                    (tool_dir / gate_script.name).write_bytes(gate_script.read_bytes())
                package_capture = directory / "package-args.txt"
                (tool_dir / "install_private_pdf_release_assets.sh").write_text(
                    '#!/usr/bin/env bash\nset -euo pipefail\n'
                    '[[ "$#" == 1 && "$1" == build/web ]]\n'
                    'printf "%s\\n" "$@" >> "$PACKAGE_CAPTURE"\n')
                bin_dir = directory / "bin"
                bin_dir.mkdir()
                git = bin_dir / "git"
                git.write_text(
                    '#!/usr/bin/env bash\nset -euo pipefail\n'
                    'if [[ "$1" == clone ]]; then mkdir -p "${@: -1}/bin";\n'
                    'elif [[ "$1" == -C && "$3" == rev-parse ]]; then\n'
                    '  printf "%s\\n" 4cf24164269a5ebf0c16a028a00727d0e77bbb05;\n'
                    'else exit 1; fi\n')
                flutter = bin_dir / "flutter"
                flutter.write_text(
                    '#!/usr/bin/env bash\nset -euo pipefail\n'
                    'if [[ "$1" == pub && "$2" == get ]]; then exit 0; fi\n'
                    '[[ "$1" == build && "$2" == web ]] || exit 1\n'
                    'printf "%s\\n" "$@" > "$CAPTURE"\n'
                    'for a in index.html flutter_bootstrap.js main.dart.js '
                    'canvaskit/canvaskit.wasm assets/assets/images/app_logo_full.png; do\n'
                    '  mkdir -p "build/web/$(dirname "$a")"; printf x > "build/web/$a";\n'
                    'done\n')
                git.chmod(0o755)
                flutter.chmod(0o755)
                capture = directory / "args.txt"
                env = {
                    "PATH": f"{bin_dir}:{os.environ['PATH']}",
                    "CAPTURE": str(capture),
                    "PACKAGE_CAPTURE": str(package_capture),
                    "TMPDIR": str(directory),
                    **CANONICAL,
                }
                if flag is not None:
                    env[OPT_IN] = flag
                subprocess.run(["bash", str(local_build)], cwd=directory, env=env,
                               capture_output=True, check=True, text=True)
                defines = [line for line in capture.read_text().splitlines()
                           if line.startswith("--dart-define=ENABLE_WRITING_RUBRIC=")]
                self.assertEqual(defines, [expected])
                self.assertEqual(package_capture.read_text().splitlines(), ["build/web"])


if __name__ == "__main__":
    unittest.main()
