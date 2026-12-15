"""Task of the release (ITOM_SETUP_RELEASE), executed inside qitom by run_in_qitom.py.

Environment variables (set by run_in_qitom.py):
    ITOM_RELEASE_TASK        pythontests, docs or website
    ITOM_RELEASE_STATUS      result file (JSON: ok, message)
    ITOM_RELEASE_LOG         output of the task
    ITOM_RELEASE_SOURCE_DIR  itomProject
    ITOM_RELEASE_BINARY_DIR  build folder
    ITOM_RELEASE_DOXYGEN     doxygen executable (task docs)
    ITOM_RELEASE_EXIT        if set, qitom is terminated at the end (exit code 0 or 1)

Tasks:
    pythontests  test suite itom/python_unittests/run_suite.py
    docs         <build>/itom/docs/userDoc/create_doc.py with doxygen, builders qthelp and
                 html, without dialogs (the dialogs of the gallery demos are answered
                 automatically)
    website      scripts of itom-project.github.io/mainsite_hidden: update the rst files of
                 the plugins from <itomProject>/plugins, build the plugin documentation and
                 the main pages of the website
"""

import json
import os
import sys
import time
import traceback
import types
import unittest

import __main__
import itom as _itom

TASK = os.environ.get("ITOM_RELEASE_TASK", "")
STATUS_FILE = os.environ["ITOM_RELEASE_STATUS"]
LOG_FILE = os.environ["ITOM_RELEASE_LOG"]
SOURCE_DIR = os.environ.get("ITOM_RELEASE_SOURCE_DIR", "")
BINARY_DIR = os.environ.get("ITOM_RELEASE_BINARY_DIR", "")
DOXYGEN = os.environ.get("ITOM_RELEASE_DOXYGEN", "")

log = open(LOG_FILE, "w", buffering=1, encoding="utf-8")


class _UiProxy:
    """itom.ui, whose dialogs are answered automatically (no user interaction).
    itom.ui itself cannot be modified, therefore a proxy module itom is used."""

    def __call__(self, *args, **kwds):
        return _itom.ui(*args, **kwds)

    def __getattr__(self, name):
        return getattr(_itom.ui, name)

    def _note(self, name, args):
        log.write("[release] dialog %s %r answered automatically\n" % (name, args[:2]))

    def msgQuestion(self, *args, **kwds):
        self._note("msgQuestion", args)
        return (_itom.ui.MsgBoxNo, "")

    def msgInformation(self, *args, **kwds):
        self._note("msgInformation", args)
        return (_itom.ui.MsgBoxOk, "")

    def msgWarning(self, *args, **kwds):
        self._note("msgWarning", args)
        return (_itom.ui.MsgBoxOk, "")

    def msgCritical(self, *args, **kwds):
        self._note("msgCritical", args)
        return (_itom.ui.MsgBoxOk, "")

    def getOpenFileName(self, *args, **kwds):
        self._note("getOpenFileName", args)
        return None

    def getOpenFileNames(self, *args, **kwds):
        self._note("getOpenFileNames", args)
        return None

    def getSaveFileName(self, *args, **kwds):
        self._note("getSaveFileName", args)
        return None

    def getExistingDirectory(self, *args, **kwds):
        self._note("getExistingDirectory", args)
        return None

    def getText(self, *args, **kwds):
        self._note("getText", args)
        return ("", False)

    def getInt(self, *args, **kwds):
        self._note("getInt", args)
        return (0, False)

    def getDouble(self, *args, **kwds):
        self._note("getDouble", args)
        return (0.0, False)

    def getItem(self, *args, **kwds):
        self._note("getItem", args)
        return ("", False)


def make_proxy():
    proxy = types.ModuleType("itom")
    proxy.__dict__.update(_itom.__dict__)
    proxy.ui = _UiProxy()
    return proxy


def run_script(folder, name, encoding="utf-8", proxy=None):
    """executes the script <folder>/<name> like a script started in itom"""
    os.chdir(folder)
    if folder not in sys.path:
        sys.path.insert(0, folder)
    path = os.path.join(folder, name)
    with open(path, encoding=encoding) as f:
        code = compile(f.read(), path, "exec")
    g = dict(__main__.__dict__)
    g["__file__"] = path
    g["__name__"] = "__main__"
    if proxy is not None:
        g["itom"] = proxy
        g["ui"] = proxy.ui
    log.write("[release] running %s\n" % path)
    exec(code, g)


def task_pythontests():
    folder = os.path.join(SOURCE_DIR, "itom", "python_unittests")
    os.chdir(folder)
    if folder not in sys.path:
        sys.path.insert(0, folder)
    import run_suite

    suite = run_suite.suite()

    # Some tests open files relative to python_unittests, but itom may change the current
    # directory (e.g. when the first plot is opened): restore it before every test class.
    def iter_tests(s):
        for t in s:
            if isinstance(t, unittest.TestSuite):
                yield from iter_tests(t)
            else:
                yield t

    def chdir_before(setup):
        def setUpClass():
            os.chdir(folder)
            setup()

        return staticmethod(setUpClass)

    for cls in {type(t) for t in iter_tests(suite)}:
        cls.setUpClass = chdir_before(cls.setUpClass)

    result = unittest.TextTestRunner(stream=log, verbosity=2).run(suite)
    message = "%d tests, %d failures, %d errors, %d skipped" % (
        result.testsRun,
        len(result.failures),
        len(result.errors),
        len(result.skipped),
    )
    return result.wasSuccessful(), message


def task_docs():
    if not DOXYGEN or not os.path.isfile(DOXYGEN):
        return False, "doxygen not found: '%s'" % DOXYGEN
    os.environ["ITOM_DOC_NONINTERACTIVE"] = "1"
    os.environ["ITOM_DOC_BUILDERS"] = "qthelp,html"
    os.environ["ITOM_DOC_DOXYGEN"] = DOXYGEN

    # The demos of the gallery (sphinx_gallery) are executed during the build and may
    # show dialogs: they get the proxy module itom. Afterwards, autodoc must see the real
    # module itom again.
    proxy = make_proxy()
    sys.modules["itom"] = proxy
    import sphinx_gallery.gen_gallery as gen_gallery

    orig_generate_gallery_rst = gen_gallery.generate_gallery_rst

    def generate_gallery_rst(*args, **kwds):
        try:
            return orig_generate_gallery_rst(*args, **kwds)
        finally:
            sys.modules["itom"] = _itom

    gen_gallery.generate_gallery_rst = generate_gallery_rst
    folder = os.path.join(BINARY_DIR, "itom", "docs", "userDoc")
    try:
        run_script(folder, "create_doc.py", encoding="iso-8859-15", proxy=proxy)
    finally:
        sys.modules["itom"] = _itom
        gen_gallery.generate_gallery_rst = orig_generate_gallery_rst

    missing = [
        p
        for p in ("build/html/index.html", "../doxygen/html/index.html")
        if not os.path.isfile(os.path.join(folder, p))
    ]
    qch = [f for f in os.listdir(os.path.join(folder, "build", "qthelp")) if f.endswith(".qch")]
    if not qch:
        missing.append("build/qthelp/*.qch")
    if missing:
        return False, "files of the documentation are missing: %s" % ", ".join(missing)
    return True, "documentation created in %s" % folder


def task_website():
    folder = os.path.join(SOURCE_DIR, "itom-project.github.io", "mainsite_hidden")
    os.environ["ITOM_PLUGINDOC_SOURCE_DIR"] = os.path.join(SOURCE_DIR, "plugins")
    for name in (
        "update_plugindoc_source__plugins.py",
        "create_plugin_documentation.py",
        "create_html_documentation.py",
    ):
        run_script(folder, name)
    return True, "website files updated in %s" % os.path.dirname(folder)


TASK_FUNCTIONS = {
    "pythontests": task_pythontests,
    "docs": task_docs,
    "website": task_website,
}

ok = False
message = ""
t0 = time.time()
orig_stdout, orig_stderr = sys.stdout, sys.stderr
orig_cwd = os.getcwd()
try:
    sys.stdout = sys.stderr = log
    if TASK not in TASK_FUNCTIONS:
        raise ValueError("unknown task '%s'" % TASK)
    ok, message = TASK_FUNCTIONS[TASK]()
except BaseException:
    ok = False
    message = traceback.format_exc()
    log.write(message)
finally:
    sys.stdout, sys.stderr = orig_stdout, orig_stderr
    os.chdir(orig_cwd)
    message = "%s (%.0f s)" % (message.strip(), time.time() - t0)
    log.write("[release] %s: %s - %s\n" % (TASK, "OK" if ok else "FAILED", message))
    log.close()
    with open(STATUS_FILE, "w", encoding="utf-8") as f:
        json.dump({"task": TASK, "ok": bool(ok), "message": message}, f, indent=2)

if os.environ.get("ITOM_RELEASE_EXIT"):
    os._exit(0 if ok else 1)
