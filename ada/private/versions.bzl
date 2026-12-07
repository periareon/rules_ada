"""GNAT toolchain versions

A mapping of platform to integrity of the archive for each GCC version in
hermetic-gnat release 2026.12.04 (https://github.com/periareon/hermetic-gnat).
"""

# AUTO-GENERATED: DO NOT MODIFY
#
# Update using the following command:
#
# ```
# bazel run //tools/update_versions
# ```

HERMETIC_GNAT_RELEASE = "2026.12.04"

GNAT_VERSIONS = {
    "13.4.0": {
        "darwin-aarch64": {
            "integrity": "sha256-7Qsre6n8+e3YXLGEgXu5o4R8Jtw7bgFX3or3J3/q8Gs=",
            "strip_prefix": "gnat-aarch64-darwin-13.4.0",
            "url": "https://github.com/periareon/hermetic-gnat/releases/download/2026.12.04/gnat-aarch64-darwin-13.4.0.tar.zst",
        },
        "darwin-x86_64": {
            "integrity": "sha256-Q6+eNDadTkW0Q0gJivPbp6jEpYqypaLooo6gHKmQDeA=",
            "strip_prefix": "gnat-x86_64-darwin-13.4.0",
            "url": "https://github.com/periareon/hermetic-gnat/releases/download/2026.12.04/gnat-x86_64-darwin-13.4.0.tar.zst",
        },
        "linux-aarch64": {
            "integrity": "sha256-n4xeJ6/Pym7uWoSPQGkzLny8VBCkz3ou3pf0oJxNL80=",
            "strip_prefix": "gnat-aarch64-linux-13.4.0",
            "url": "https://github.com/periareon/hermetic-gnat/releases/download/2026.12.04/gnat-aarch64-linux-13.4.0.tar.zst",
        },
        "linux-x86_64": {
            "integrity": "sha256-xbFp0/e16s+Yc3Xtycld/uCLgfCgZTavaT2rryBpc9U=",
            "strip_prefix": "gnat-x86_64-linux-13.4.0",
            "url": "https://github.com/periareon/hermetic-gnat/releases/download/2026.12.04/gnat-x86_64-linux-13.4.0.tar.zst",
        },
        "windows-x86_64": {
            "integrity": "sha256-9LeU2/1IHoLjnustC34GuUi9WdCyV0GLt/n1W0IoOsY=",
            "strip_prefix": "gnat-x86_64-windows64-13.4.0",
            "url": "https://github.com/periareon/hermetic-gnat/releases/download/2026.12.04/gnat-x86_64-windows64-13.4.0.tar.zst",
        },
    },
    "14.4.0": {
        "darwin-aarch64": {
            "integrity": "sha256-HOUy1cERtrF0icFmQZ05r86MOpmrFPIZf9FcYil7Shs=",
            "strip_prefix": "gnat-aarch64-darwin-14.4.0",
            "url": "https://github.com/periareon/hermetic-gnat/releases/download/2026.12.04/gnat-aarch64-darwin-14.4.0.tar.zst",
        },
        "darwin-x86_64": {
            "integrity": "sha256-74Cc7gMg/KWbTBNxfbifa2LAoHEM14KiMby/QkM8qzE=",
            "strip_prefix": "gnat-x86_64-darwin-14.4.0",
            "url": "https://github.com/periareon/hermetic-gnat/releases/download/2026.12.04/gnat-x86_64-darwin-14.4.0.tar.zst",
        },
        "linux-aarch64": {
            "integrity": "sha256-+WcOcgpbXG8N4ObPX27A7Jrjb9rctHUZBflGxak3q4w=",
            "strip_prefix": "gnat-aarch64-linux-14.4.0",
            "url": "https://github.com/periareon/hermetic-gnat/releases/download/2026.12.04/gnat-aarch64-linux-14.4.0.tar.zst",
        },
        "linux-x86_64": {
            "integrity": "sha256-n3JD33XAqhrEq7nxserGiGYXvpIKWI1UnMPCd8TYEQU=",
            "strip_prefix": "gnat-x86_64-linux-14.4.0",
            "url": "https://github.com/periareon/hermetic-gnat/releases/download/2026.12.04/gnat-x86_64-linux-14.4.0.tar.zst",
        },
        "windows-x86_64": {
            "integrity": "sha256-s+8PIQ3gyCrdcUMiY4lqhzJ1zbnBqcsqMIzdbQxS92w=",
            "strip_prefix": "gnat-x86_64-windows64-14.4.0",
            "url": "https://github.com/periareon/hermetic-gnat/releases/download/2026.12.04/gnat-x86_64-windows64-14.4.0.tar.zst",
        },
    },
    "15.3.0": {
        "darwin-aarch64": {
            "integrity": "sha256-f2xtHS+1IN+geAgpSst+Lru0OpbAGXUZJ4POXt+MeXU=",
            "strip_prefix": "gnat-aarch64-darwin-15.3.0",
            "url": "https://github.com/periareon/hermetic-gnat/releases/download/2026.12.04/gnat-aarch64-darwin-15.3.0.tar.zst",
        },
        "darwin-x86_64": {
            "integrity": "sha256-SXZX+obJn46OqcU9Fl8XOKyCQxvihH4sVwKmRFHB+YE=",
            "strip_prefix": "gnat-x86_64-darwin-15.3.0",
            "url": "https://github.com/periareon/hermetic-gnat/releases/download/2026.12.04/gnat-x86_64-darwin-15.3.0.tar.zst",
        },
        "linux-aarch64": {
            "integrity": "sha256-J1r9cfqmmfl62GJf+Ce8Cv6pfrttObp1SqTDJmzLYXc=",
            "strip_prefix": "gnat-aarch64-linux-15.3.0",
            "url": "https://github.com/periareon/hermetic-gnat/releases/download/2026.12.04/gnat-aarch64-linux-15.3.0.tar.zst",
        },
        "linux-x86_64": {
            "integrity": "sha256-jdG+qPmHNAzp/uDiDAnnLrFe/UWDczsH0YmjFOBjVr8=",
            "strip_prefix": "gnat-x86_64-linux-15.3.0",
            "url": "https://github.com/periareon/hermetic-gnat/releases/download/2026.12.04/gnat-x86_64-linux-15.3.0.tar.zst",
        },
        "windows-x86_64": {
            "integrity": "sha256-yNbQsEXQOBuLYfk1ZwqH8nzR2s/OZr10A1gActtvqCU=",
            "strip_prefix": "gnat-x86_64-windows64-15.3.0",
            "url": "https://github.com/periareon/hermetic-gnat/releases/download/2026.12.04/gnat-x86_64-windows64-15.3.0.tar.zst",
        },
    },
    "16.1.0": {
        "darwin-aarch64": {
            "integrity": "sha256-AgnMRZf0ABZkWEdajFNr7VVGRf+G3Mqsi12z1vIuT4Q=",
            "strip_prefix": "gnat-aarch64-darwin-16.1.0",
            "url": "https://github.com/periareon/hermetic-gnat/releases/download/2026.12.04/gnat-aarch64-darwin-16.1.0.tar.zst",
        },
        "darwin-x86_64": {
            "integrity": "sha256-GHHnmYiDvEacjNNGr4enCw0K2gogXOnUQvzdRMiB3ko=",
            "strip_prefix": "gnat-x86_64-darwin-16.1.0",
            "url": "https://github.com/periareon/hermetic-gnat/releases/download/2026.12.04/gnat-x86_64-darwin-16.1.0.tar.zst",
        },
        "linux-aarch64": {
            "integrity": "sha256-lPgtmjrs2LaeE1UjwsxaQQLsBrPjRV08oBtBZmLMJ4Q=",
            "strip_prefix": "gnat-aarch64-linux-16.1.0",
            "url": "https://github.com/periareon/hermetic-gnat/releases/download/2026.12.04/gnat-aarch64-linux-16.1.0.tar.zst",
        },
        "linux-x86_64": {
            "integrity": "sha256-y4Ef8IplGSMGEvrDpy+M+ql8gG9sENcZydU95zs/a3U=",
            "strip_prefix": "gnat-x86_64-linux-16.1.0",
            "url": "https://github.com/periareon/hermetic-gnat/releases/download/2026.12.04/gnat-x86_64-linux-16.1.0.tar.zst",
        },
        "windows-x86_64": {
            "integrity": "sha256-mtQMhFnzEG5f2sOyACK/UJpCoYRJKBae378evKLtO4s=",
            "strip_prefix": "gnat-x86_64-windows64-16.1.0",
            "url": "https://github.com/periareon/hermetic-gnat/releases/download/2026.12.04/gnat-x86_64-windows64-16.1.0.tar.zst",
        },
    },
}

DEFAULT_GNAT_VERSION = "16.1.0"
