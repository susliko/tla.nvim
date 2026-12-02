local library = require("tla.library")
local eq = assert.are.same

local function touch(path)
	vim.fn.mkdir(vim.fs.dirname(path), "p")
	vim.fn.writefile({}, path)
end

local function make_tree(files)
	local root = vim.fs.normalize(vim.fn.tempname())
	for _, f in ipairs(files) do
		touch(root .. "/" .. f)
	end
	return root
end

describe("library_path resolve:", function()
	local spec = "/some/dir/Main.tla"

	it("nil gives no directories", function()
		eq({}, library.resolve(nil, spec))
	end)

	it("list is passed through and normalized", function()
		eq({ "/a/b", "/c" }, library.resolve({ "/a/b/", "/c" }, spec))
	end)

	it("function result is used", function()
		local got
		local dirs = library.resolve(function(file)
			got = file
			return { "/x", "/y" }
		end, spec)
		eq(spec, got)
		eq({ "/x", "/y" }, dirs)
	end)

	it("function returning nil gives no directories", function()
		eq({}, library.resolve(function() end, spec))
	end)

	it("rejects unsupported values", function()
		assert.has_error(function()
			library.resolve(42, spec)
		end)
		assert.has_error(function()
			library.resolve("everything", spec)
		end)
	end)
end)

describe("library_path auto:", function()
	local notify = vim.notify
	local warnings

	before_each(function()
		warnings = {}
		vim.notify = function(msg, level)
			table.insert(warnings, { msg = msg, level = level })
		end
	end)

	after_each(function()
		vim.notify = notify
	end)

	it("lists sibling module directories, sorted, without the spec dir", function()
		local root = make_tree({ ".tlaroot", "System/Main.tla", "Core/B.tla", "Components/A.tla" })
		local dirs = library.resolve("auto", root .. "/System/Main.tla")
		eq({ root .. "/Components", root .. "/Core" }, dirs)
		eq({}, warnings)
	end)

	it("lists each directory once", function()
		local root = make_tree({ ".tlaroot", "System/Main.tla", "Core/B.tla", "Core/C.tla" })
		eq({ root .. "/Core" }, library.resolve("auto", root .. "/System/Main.tla"))
	end)

	it("includes the root itself when it holds modules", function()
		local root = make_tree({ ".tlaroot", "Common.tla", "System/Main.tla" })
		eq({ root }, library.resolve("auto", root .. "/System/Main.tla"))
	end)

	it("skips ignored directories", function()
		local root = make_tree({
			".tlaroot",
			"System/Main.tla",
			".git/X.tla",
			"states/Y.tla",
			"node_modules/Z.tla",
			"Core/B.tla",
		})
		eq({ root .. "/Core" }, library.resolve("auto", root .. "/System/Main.tla"))
	end)

	it("ignores files that are not .tla", function()
		local root = make_tree({ ".tlaroot", "System/Main.tla", "Docs/notes.txt", "Docs/a.tla.bak" })
		eq({}, library.resolve("auto", root .. "/System/Main.tla"))
	end)

	it("warns about modules with the same name", function()
		local root = make_tree({ ".tlaroot", "System/Main.tla", "One/Dup.tla", "Two/Dup.tla" })
		local dirs = library.resolve("auto", root .. "/System/Main.tla")
		eq({ root .. "/One", root .. "/Two" }, dirs)
		eq(1, #warnings)
		eq(vim.log.levels.WARN, warnings[1].level)
		assert.truthy(warnings[1].msg:find("Dup", 1, true))
	end)

	it("prefers the first root marker over a nearer one", function()
		-- .tlaroot sits at the top, .git is closer to the spec
		local root = make_tree({ ".tlaroot", "Shared/S.tla", "proj/.git/HEAD", "proj/System/Main.tla" })
		local spec = root .. "/proj/System/Main.tla"
		eq({ root .. "/Shared" }, library.resolve("auto", spec))
	end)

	it("falls back to the next marker when the first is missing", function()
		local root = make_tree({ ".git/HEAD", "System/Main.tla", "Core/B.tla" })
		eq({ root .. "/Core" }, library.resolve("auto", root .. "/System/Main.tla"))
	end)

	it("falls back to the working directory when no marker is found", function()
		local root = make_tree({ "System/Main.tla", "Core/B.tla" })
		local old = vim.fn.getcwd()
		vim.fn.chdir(root)
		local dirs = library.resolve("auto", root .. "/System/Main.tla", { "no-such-marker" })
		vim.fn.chdir(old)
		eq({ root .. "/Core" }, dirs)
	end)

	it("uses custom root markers", function()
		local root = make_tree({ "tla.root", "System/Main.tla", "Core/B.tla" })
		local dirs = library.resolve("auto", root .. "/System/Main.tla", { "tla.root" })
		eq({ root .. "/Core" }, dirs)
	end)
end)
