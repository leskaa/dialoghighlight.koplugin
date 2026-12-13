"""Run the KOReader fixture or EPUB profiler with a local Linux Docker engine."""

import os
from pathlib import Path
import subprocess
import sys


HERE = Path(__file__).resolve().parent


def main():
    args = ["docker", "run", "--rm", "--network=none"]
    if sys.platform == "linux":
        args.extend(["--user", f"{os.getuid()}:{os.getgid()}"])

    plugin = HERE.parents[1] / "dialoghighlight.koplugin"
    if os.environ.get("PROFILE_EPUB"):
        book = Path(os.environ["PROFILE_EPUB"]).resolve(strict=True)
        args.extend(["-v", f"{book}:/book.epub:ro", "-e", "PROFILE_EPUB=/book.epub",
                     "-e", "PROFILE_NIGHT", "-e", "VERIFY_BOXES"])
        if os.environ.get("PROFILE_PLUGIN"):
            plugin = Path(os.environ["PROFILE_PLUGIN"]).resolve(strict=True)
            args.extend(["-e", "PROFILE_PLUGIN=/plugin"])
    args.extend(["-v", f"{plugin}:/plugin:ro"])

    if os.environ.get("KO_TEST_ARTIFACTS"):
        output = Path(os.environ["KO_TEST_ARTIFACTS"]).resolve()
        output.mkdir(parents=True, exist_ok=True)
        print(f"Host artifacts: {output}", flush=True)
        args.extend(["-v", f"{output}:/artifacts", "-e", "KO_TEST_ARTIFACTS=/artifacts"])

    image = subprocess.check_output(["docker", "build", "--quiet", str(HERE)], text=True).strip()
    return subprocess.call([*args, image])


if __name__ == "__main__":
    sys.exit(main())
