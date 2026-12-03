# Sourced by the build and test scripts. A full Xcode refuses to run until its licence has been
# accepted; the Command Line Tools are enough for Blurr, so fall back to them.
CLT=/Library/Developer/CommandLineTools
if ! swift --version >/dev/null 2>&1 && [ -d "$CLT" ]; then
  export DEVELOPER_DIR="$CLT"
fi
