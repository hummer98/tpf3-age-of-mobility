-- The mod's version (semver MAJOR.MINOR.PATCH), the one place it is kept.
-- Raised by tools/release.py (docs/release.md), which also tags the commit
-- vMAJOR.MINOR.PATCH; tools/generate.lua derives mod.json's revision from
-- it. Between releases it stays at the last released version and the build
-- id (core/build.lua) tells the builds apart. Logged at load as
-- "running vX.Y.Z (build ...)" and read by the GUI through core.VERSION.
return "0.11.0"
