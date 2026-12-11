-- Hammerspoon 脚本：Alt+J 切换 Ghostty，只在主显示器（拥有菜单栏的屏幕）上出现
local spaces = require("hs.spaces")
local mts = require("move-to-space")
local screen = require("hs.screen")
local app = hs.application
local hotkey = hs.hotkey
local eventtap = hs.eventtap
local console = hs.console -- 用于彩色打印（可选）

local APP_NAME = "Ghostty" -- 目标应用名称

-- 布局模式开关：true = 每次弹出全屏铺满主显示器；false = 恢复到上次隐藏时的位置
local FULLSCREEN = false

-- 自己发起的切 Desktop / 搬窗期间，space watcher 不能 hide
local selfMoving = false

-----------------------------------------------------------------
-- 1️⃣ 把窗口强制放到 **主显示器**（primaryScreen）并按比例缩放
-----------------------------------------------------------------
local function placeOnPrimaryScreen(win)
	if not win then
		return
	end

	-- restore 模式：完全不碰 frame，hide/show 本身不会改变窗口位置，
	-- 窗口天然停留在用户上次摆放的地方，只需要聚焦即可
	if not FULLSCREEN then
		win:focus()
		print("[placeOnPrimaryScreen] restore 模式，保持窗口原位置")
		return
	end

	local primaryScr = screen.primaryScreen() -- 主显示器（拥有菜单栏的那块屏幕）
	local scrFrm = primaryScr:frame()

	local newFrm = {
		x = scrFrm.x,
		y = scrFrm.y,
		w = scrFrm.w,
		h = scrFrm.h,
	}

	win:setFrame(newFrm, 0) -- 立即生效
	win:focus()
	print("[placeOnPrimaryScreen] 窗口已放置于主显示器，frame =", newFrm)
end

-----------------------------------------------------------------
-- 2️⃣ 把窗口弄到 targetSpace（当前 Desktop）
--   已在当前 Desktop → 直接 focus（零成本）
--   在别的 Desktop → ⌥N 切过去 → focus → 按住标题栏 + ⌥目标（macOS 26 上唯一可行的搬窗路径）
-----------------------------------------------------------------
local function moveWindowToSpace(win, targetSpace)
	if not win then
		return
	end

	local winSpaces = spaces.windowSpaces(win) or {}
	local here = false
	for _, sid in ipairs(winSpaces) do
		if sid == targetSpace then
			here = true
			break
		end
	end
	if here then
		placeOnPrimaryScreen(win)
		return
	end

	local cur = winSpaces[1]
	local fromIndex = mts.desktopIndexOf(cur)
	local toIndex = mts.desktopIndexOf(targetSpace)
	if not (fromIndex and toIndex) then
		print("[moveWindowToSpace] 找不到 Desktop 编号，放弃搬窗")
		return
	end

	print("[moveWindowToSpace] Ghostty 在 Desktop " .. fromIndex .. " → 搬回 " .. toIndex)
	selfMoving = true
	mts.switchToDesktop(fromIndex)

	-- 等切桌面动画结束再 focus，否则系统会跟着 focus 再切一次
	hs.timer.doAfter(0.9, function()
		win:focus()
		hs.timer.doAfter(0.15, function()
			mts.moveFocusedWindowToDesktop(toIndex)
			-- 搬窗（拖拽 + ⌥N）期间不能 hide，否则窗口会被系统钉到所有 Desktop
			hs.timer.doAfter(2.2, function()
				selfMoving = false
			end)
		end)
	end)
end

-----------------------------------------------------------------
-- 3️⃣ 主热键：Alt+J
-----------------------------------------------------------------
hotkey.bind({ "alt" }, "j", function()
	local ghostty = app.get(APP_NAME)
	-- 已经在前台 → 隐藏
	if ghostty and ghostty:isFrontmost() then
		-- 1. 把 Ghostty 藏起来
		ghostty:hide()
		-- 2. 选择当前 Space 中的下一个可聚焦窗口（不是 Ghostty）
		hs.timer.doAfter(0.05, function()
			local wins = hs.window.orderedWindows() or {}
			for _, w in ipairs(wins) do
				local owner = w:application()
				-- 跳过 Ghostty 自己
				if owner and owner:name() ~= APP_NAME then
					-- 只要是标准窗口而且可见，就让它上来
					if w:isStandard() and w:isVisible() then
						w:focus()
						print(
							"[hotkey] Ghostty 隐藏 -> 焦点切到同一 Space 内窗口: "
								.. (owner:name() or "(unknown app)")
								.. " / "
								.. (w:title() or "(untitled)")
						)
						return
					end
				end
			end
			-- 如果这个 Space 里除了 Ghostty 没别的窗口（纯桌面）
			print("[hotkey] Ghostty 隐藏，但当前 Space 没有其他窗口可聚焦（停留在桌面）")
		end)
		return
	end

	-- 当前 Space（目标 Space）
	local curSpace = spaces.activeSpaceOnScreen()
	print("[hotkey] 当前 Space =", curSpace)

	-----------------------------------------------------------------
	-- 若 Ghostty 未运行 → 启动并监听 launch 事件
	-----------------------------------------------------------------
	if not ghostty then
		if not app.launchOrFocus(APP_NAME) then
			hs.alert.show("启动 " .. APP_NAME .. " 失败")
			return
		end

		local watcher = nil
		watcher = app.watcher.new(function(name, event, appObj)
			if event == app.watcher.launched and name == APP_NAME then
				appObj:hide() -- 先隐藏，防止闪现
				local win = appObj:mainWindow()
				if win then
					moveWindowToSpace(win, curSpace)
				end
				watcher:stop()
				print("[watcher] Ghostty 启动完成并已移动")
			end
		end)
		watcher:start()
		print("[hotkey] 已创建并启动 Ghostty 启动 watcher")
		return
	end

	-----------------------------------------------------------------
	-- 已经在运行 → 直接搬窗口
	-----------------------------------------------------------------
	local win = ghostty:mainWindow()
	if win then
		moveWindowToSpace(win, curSpace)
	else
		print("[hotkey] 未能获取 Ghostty 主窗口")
	end
end)

-----------------------------------------------------------------
-- 4️⃣ Space 变化监听：一旦切到别的 Space，就隐藏 Ghostty
-----------------------------------------------------------------
local ghosttySpaceWatcher = spaces.watcher.new(function()
	if selfMoving then
		return
	end
	local ghostty = app.get(APP_NAME)
	if ghostty then
		ghostty:hide()
		print("[spaceWatcher] 检测到 Space 变化，已隐藏 Ghostty")
	end
end)
ghosttySpaceWatcher:start()
print("[init] Ghostty Space watcher 已启动")

-----------------------------------------------------------------
-- 5️⃣（可选）在 Space 变化时强制把 Ghostty 拉回主显示器
-----------------------------------------------------------------
-- 如果你希望即使在隐藏状态下也保证它仍然位于主显示器，
-- 可以在上面的 watcher 里再调用一次 placeOnPrimaryScreen：
--
-- local win = ghostty:mainWindow()
-- if win then placeOnPrimaryScreen(win) end
--
-----------------------------------------------------------------
hs.alert.show("Ghostty 脚本已加载（Alt+J，" .. (FULLSCREEN and "全屏模式" or "恢复位置模式") .. "）")
