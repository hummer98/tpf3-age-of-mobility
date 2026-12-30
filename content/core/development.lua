-- Whether this is a development build, the one place it is kept: true in the
-- repository, false in what is published (docs/release.md). A feature still
-- being made (developing = true, core/registry.lua) runs in a development
-- build whatever the settings, and in a published one not at all, whatever
-- the settings. After a change: luajit tools/generate.lua.
return false
