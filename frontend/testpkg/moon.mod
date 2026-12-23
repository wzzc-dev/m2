// Local workspace member used by the frontend acceptance tests to
// exercise the import/using subset. It is NOT a member of the
// top-level moon.work; the frontend resolves it by its module name
// `wzzc-dev/testpkg` through the `moon.work` members lookup (see
// `frontend/import_test.mbt` and the import/using section of
// `frontend/README.md`).
name = "wzzc-dev/testpkg"

version = "0.1.0"

readme = ""

repository = ""

license = "Apache-2.0"

keywords = [ ]

preferred_target = "native"

description = "Tiny local package exporting pub functions for the frontend import/using acceptance tests"
