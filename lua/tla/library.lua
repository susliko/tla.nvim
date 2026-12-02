local M = {}

M.path_sep = vim.fn.has("win32") == 1 and ";" or ":"
M.default_root_markers = { ".tlaroot", ".git" }
M.ignored_dirs = { [".git"] = true, states = true, node_modules = true }

local function find_root(start, markers)
  for _, marker in ipairs(markers) do
    local hit = vim.fs.find(marker, { path = start, upward = true, limit = 1 })[1]
    if hit then
      return vim.fs.dirname(hit)
    end
  end
  local cwd = vim.fs.normalize(vim.fn.getcwd())
  return vim.startswith(start, cwd) and cwd or start
end

-- Every directory under the project root that contains .tla files,
-- excluding the spec's own directory (TLC searches that already).
function M.discover(tla_file, markers)
  local spec_dir = vim.fs.normalize(vim.fs.dirname(tla_file))
  local root = find_root(spec_dir, markers or M.default_root_markers)
  local dirs, seen_dir, seen_module = {}, {}, {}

  for rel, kind in vim.fs.dir(root, {
    depth = 20,
    skip = function(name) return not M.ignored_dirs[vim.fs.basename(name)] end,
  }) do
    if kind == "file" and rel:match("%.tla$") then
      local dir = vim.fs.normalize(vim.fs.joinpath(root, vim.fs.dirname(rel)))
      local file = vim.fs.joinpath(dir, vim.fs.basename(rel))
      local module = vim.fs.basename(rel):gsub("%.tla$", "")
      if seen_module[module] and seen_module[module] ~= file then
        vim.notify(("[tla.nvim] module %s found twice:\n  %s\n  %s")
          :format(module, seen_module[module], file), vim.log.levels.WARN)
      end
      seen_module[module] = seen_module[module] or file
      if dir ~= spec_dir and not seen_dir[dir] then
        seen_dir[dir] = true
        table.insert(dirs, dir)
      end
    end
  end

  table.sort(dirs)
  return dirs
end

-- setting: nil | "auto" | string[] | fun(tla_file): string[]
function M.resolve(setting, tla_file, markers)
  local dirs
  if setting == nil then
    return {}
  elseif setting == "auto" then
    dirs = M.discover(tla_file, markers)
  elseif type(setting) == "function" then
    dirs = setting(tla_file) or {}
  elseif type(setting) == "table" then
    dirs = setting
  else
    error("[tla.nvim] library_path must be nil, 'auto', a list or a function")
  end
  return vim.tbl_map(vim.fs.normalize, dirs)
end

return M
