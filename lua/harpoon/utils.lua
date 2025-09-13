local M = {}

function M.trim(str)
    return str:gsub("^%s+", ""):gsub("%s+$", "")
end
function M.remove_duplicate_whitespace(str)
    return str:gsub("%s+", " ")
end

function M.split(str, sep)
    if sep == nil then
        sep = "%s"
    end
    local t = {}
    for s in string.gmatch(str, "([^" .. sep .. "]+)") do
        table.insert(t, s)
    end
    return t
end

function M.is_white_space(str)
    return str:gsub("%s", "") == ""
end

-- Normalize path to handle both relative and absolute paths
function M.normalize_path(path)
  if not path or path == "" then
    return ""
  end

  -- Handle both absolute paths and relative paths from cwd
  if path:sub(1, 1) ~= "/" and path:sub(1, 1) ~= "~" then
    -- It's a relative path, convert to absolute
    local cwd = vim.fn.getcwd()
    path = vim.fn.simplify(cwd .. "/" .. path)
  end

  -- Expand home directory if needed
  if path:sub(1, 1) == "~" then
    path = vim.fn.expand(path)
  end

  -- Normalize the path (resolve symlinks, normalize separators)
  path = vim.fn.resolve(path)
  path = vim.fn.fnamemodify(path, ":p")

  return path
end

return M
