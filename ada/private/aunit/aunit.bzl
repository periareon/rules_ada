"""AUnit source archive."""

load("@bazel_tools//tools/build_defs/repo:http.bzl", "http_archive")

AUNIT_VERSION = "26.0.0"

def aunit_repository(name):
    """Fetch the AUnit sources and expose them as an `ada_library`.

    Args:
        name: The name of the repository.
    """
    http_archive(
        name = name,
        urls = ["https://github.com/AdaCore/aunit/archive/refs/tags/v{}.tar.gz".format(AUNIT_VERSION)],
        integrity = "sha256-udFxsngGunf8tSjdU7E5ZrBhAnrvV7WPcw2nL6wFsG0=",
        strip_prefix = "aunit-{}".format(AUNIT_VERSION),
        build_file = Label("//ada/private/aunit:BUILD.aunit.bazel"),
    )
