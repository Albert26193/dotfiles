-- VS Code / Cursor 窗口按 SSH host 结尾分类到 Desktop，并把错位的窗口搬过去
-- 标题格式：[●]文件 — 文件夹 [SSH: root.21.91.146.49-pod7] — Profile
-- 取 SSH host 结尾（pod7 / tjj8 / cvm），按 DESKTOP_MAP → 结尾数字 决定目标 Desktop
-- 窗口列表走 CGWindowList（全部 Space，需要「屏幕录制」权限才拿得到标题）
-- 触发：ab.space.vsc（albert-scripts/src/osx/space.sh）

local spaces = require("hs.spaces")
local mts = require("move-to-space")

local M = {}

-- 显式映射优先；未列出的按结尾数字（pod3 → 3，aio1 → 1）
M.DESKTOP_MAP = {
	tjj8 = 8,
	cvm = 9,
}

-- CGWindowList 里的 owner 名字 → 显示名
local APP_NAMES = {
	["Visual Studio Code"] = "Code",
	Code = "Code", -- 新版 VS Code 的 owner 名
	Cursor = "Cursor",
}

-- 全部 Space 的窗口 + 标题；浏览器窗口标题由系统按「屏幕录制」权限解锁
local LIST_WINDOWS = [[
ObjC.import('CoreGraphics');
var arr = ObjC.deepUnwrap(ObjC.castRefToObject($.CGWindowListCopyWindowInfo(0, 0)));
var out = [];
for (var i = 0; i < arr.length; i++) {
	var w = arr[i];
	var b = w.kCGWindowBounds || {};
	if (w.kCGWindowLayer === 0 && b.Height > 100) {
		out.push([w.kCGWindowNumber, w.kCGWindowOwnerName, w.kCGWindowName || '']);
	}
}
JSON.stringify(out);
]]

--- "root.21.91.146.49-pod7" → "pod7"；"root.9.134.133.244.cvm" → "cvm"
function M.hostSuffix(host)
	return host:match("[-.]([%a]+%d*)$")
end

--- 结尾 → Desktop 编号；无法确定返回 nil
function M.desktopFor(suffix)
	if not suffix then
		return nil
	end
	return M.DESKTOP_MAP[suffix] or tonumber(suffix:match("(%d+)$"))
end

--- 解析标题：返回 { host, suffix, folder }；本地窗口 host 为 nil
function M.parseTitle(title)
	local host = title:match("%[SSH: ([^%]]+)%]")
	local folder = title:match("([^—]-)%s*%[SSH:") or title
	folder = folder:gsub("^.*— ", ""):gsub("^%s+", ""):gsub("%s+$", "")
	return {
		host = host,
		suffix = host and M.hostSuffix(host),
		folder = folder,
	}
end

--- 某屏的 user Space 列表（Mission Control 从左到右 = Desktop 1..N）
local function screenSpaces(screen)
	local out = {}
	for _, sid in ipairs(spaces.allSpaces()[screen:getUUID()] or {}) do
		if spaces.spaceType(sid) == "user" then
			out[#out + 1] = sid
		end
	end
	return out
end

--- Space id → 该屏上的 Desktop 序号（两块屏各自从 1 数）
local function desktopIndex()
	local map = {}
	for _, screen in ipairs(hs.screen.allScreens()) do
		for i, sid in ipairs(screenSpaces(screen)) do
			map[sid] = i
		end
	end
	return map
end

--- 全部 Space 的 VS Code / Cursor 标准窗：{ id, app, title }
local function listWindows()
	local ok, res = hs.osascript.javascript(LIST_WINDOWS)
	if not ok then
		return nil, res
	end
	local windows = {}
	for _, w in ipairs(hs.json.decode(res) or {}) do
		local app = APP_NAMES[w[2]]
		if app then
			windows[#windows + 1] = { id = w[1], app = app, title = w[3] }
		end
	end
	return windows
end

--- 扫描全部 Desktop 上的 VS Code / Cursor 窗口
function M.scan()
	local windows, err = listWindows()
	if not windows then
		return nil, err
	end
	local index = desktopIndex()
	local out = {}
	for _, w in ipairs(windows) do
		local info = M.parseTitle(w.title)
		info.id = w.id
		info.title = w.title
		info.app = w.app
		info.current = index[(spaces.windowSpaces(w.id) or {})[1] or -1]
		info.target = M.desktopFor(info.suffix)
		out[#out + 1] = info
	end
	table.sort(out, function(a, b)
		return (a.target or 99) < (b.target or 99)
	end)
	return out
end

function M.report()
	local items, err = M.scan()
	if not items then
		return "读取窗口失败：" .. tostring(err)
	end
	local lines = {}
	for _, i in ipairs(items) do
		lines[#lines + 1] = string.format(
			"D%-2s ← %-5s %-6s %-28s now D%s%s",
			i.target or "?",
			i.suffix or "local",
			i.app,
			i.folder,
			i.current or "?",
			i.target and i.current and i.target ~= i.current and " ⚠" or ""
		)
	end
	if #lines == 0 then
		return "（没有 VS Code / Cursor 窗口）"
	end
	return table.concat(lines, "\n")
end

--- 错位窗口计划，每行：当前 Desktop \t 目标 Desktop \t 窗口 id \t 标题
function M.plan()
	local lines = {}
	for _, i in ipairs(M.scan() or {}) do
		if i.target and i.current and i.target ~= i.current then
			lines[#lines + 1] = table.concat({ i.current, i.target, i.id, i.title }, "\t")
		end
	end
	return table.concat(lines, "\n")
end

--- 切到窗口所在的 Space（任意屏、任意编号）
function M.switchTo(id)
	local sid = (spaces.windowSpaces(id) or {})[1]
	return sid ~= nil and spaces.gotoSpace(sid) == true
end

--- 聚焦当前 Space 上的窗口，搬到目标 Desktop
function M.move(id, target)
	local win = hs.window.get(id)
	if not win then
		return false
	end
	win:focus()
	hs.timer.doAfter(0.2, function()
		mts.moveFocusedWindowToDesktop(target)
	end)
	return true
end

return M
