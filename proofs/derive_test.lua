-- The derivation script is the single source of a package entry: both the register and reconcile
-- workflows call it. These proofs run it the way the workflows do, on a scratch checkout, and read
-- the entry it writes.

local function derive(t, manifest, extra)
  local dir = t:tempdir()
  fs.mkdir(dir .. "/pkg")
  fs.mkdir(dir .. "/registry")
  if manifest then fs.write(dir .. "/pkg/prova.toml", manifest) end
  local argv = {
    "python3", "scripts/derive_entry.py",
    "--plugin-dir", dir .. "/pkg",
    "--repo", "https://github.com/prova-rs/prova-example",
    "--ref", "v1.2",
    "--out-dir", dir .. "/registry",
  }
  for _, a in ipairs(extra or {}) do argv[#argv + 1] = a end
  local r = shell.run(argv)
  local entry = fs.exists(dir .. "/registry/example.toml") and fs.read(dir .. "/registry/example.toml")
  return r, entry
end

prova.test("a [package] manifest derives an entry", function(t)
  local r, entry = derive(t, [==[
[package]
name        = "example"
description = "An example package"

[[package.topologies]]
name     = "stack"
factory  = "stack"
requires = ["docker"]
]==])
  t:expect(r.code):equals(0)
  t:expect(entry):contains('name         = "example"')
  t:expect(entry):contains('description  = "An example package"')
  t:expect(entry):contains('latest       = "v1.2"')
  t:expect(entry):contains('topologies = ["stack"]')
  t:expect(entry):contains('requires   = ["docker"]')
end)

prova.test("a pre-0.30 [plugin] manifest still derives an entry", function(t)
  local r, entry = derive(t, [==[
[plugin]
name        = "example"
description = "An older package"
]==])
  t:expect(r.code):equals(0)
  t:expect(entry):contains('description  = "An older package"')
end)

prova.test("a manifest declaring neither section is refused with exit 2", function(t)
  local r, entry = derive(t, [==[
[requires]
prova = ">= 0.30"
]==], { "--description-fallback", "would otherwise be enough" })
  t:expect(r.code):equals(2)
  t:expect(r.stderr):contains("declares neither [package] nor [plugin]")
  t:expect(entry):is_falsy()
end)

prova.test("the workflows detect both section names", function(t)
  for _, wf in ipairs({ ".github/workflows/register.yml", ".github/workflows/reconcile.yml" }) do
    t:expect(fs.read(wf), wf):contains([[grep -qE '^\[(package|plugin)\]']])
  end
end)
