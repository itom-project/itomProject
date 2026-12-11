"""Smoke test of an installed itom package.

Run it with the installed itom:  qitom run=package_smoke_test.py   (Linux: itom run=...)

The result is written to the file given by the environment variable ITOM_SMOKE_TEST_RESULT
(default: package_smoke_test_result.txt next to this script). If ITOM_SMOKE_TEST_EXIT is set,
itom is terminated at the end with exit code 0 (all checks passed) or 1, which is used by the
CI workflow .github/workflows/packages.yml.
"""
import os
import sys
import traceback

import itom

RESULT_FILE = os.environ.get(
    "ITOM_SMOKE_TEST_RESULT",
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "package_smoke_test_result.txt"),
)
# plugins that are built on all platforms without third party SDKs
REQUIRED_PLUGINS = os.environ.get(
    "ITOM_SMOKE_TEST_PLUGINS", "DummyGrabber,DummyMotor,BasicFilters,DataObjectIO"
).split(",")

lines = []
ok = True


def check(name, func):
    global ok
    try:
        res = func()
        lines.append("OK    {}{}".format(name, f": {res}" if res is not None else ""))
    except Exception as ex:
        ok = False
        lines.append(f"FAIL  {name}: {ex}")


def plugin_loaded(name):
    if not itom.pluginLoaded(name):
        raise RuntimeError("not loaded")


def grab():
    cam = itom.dataIO("DummyGrabber")
    cam.startDevice()
    cam.acquire()
    image = itom.dataObject()
    cam.getVal(image)
    cam.stopDevice()
    return f"image {image.shape}"


def plots():
    import numpy as np

    x = np.linspace(-6.0, 6.0, 200)
    itom.plot1(itom.dataObject(np.sin(x)))
    itom.plot2(itom.dataObject(np.outer(np.sin(x), np.cos(x)).astype("float32")))
    return "1D and 2D"


try:
    lines.append(f"python: {sys.version.split()[0]} ({sys.prefix})")
    check("numpy", lambda: __import__("numpy").__version__)
    check("itom version", lambda: itom.version(1)["itom"]["itom_Version"])
    for plugin in REQUIRED_PLUGINS:
        check("plugin " + plugin, lambda p=plugin: plugin_loaded(p))
    check("DummyGrabber acquire", grab)
    check("plots", plots)
except Exception:
    ok = False
    lines.append(traceback.format_exc())
finally:
    lines.append("RESULT: OK" if ok else "RESULT: FAILED")
    with open(RESULT_FILE, "w") as f:
        f.write("\n".join(lines) + "\n")

if os.environ.get("ITOM_SMOKE_TEST_EXIT"):
    os._exit(0 if ok else 1)
