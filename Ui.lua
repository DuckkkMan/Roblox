-- UIPack Studio Installer
-- Execute este arquivo inteiro na Command Bar em modo de edição.
-- Usa a interface que já existe em StarterGui.UIPack e instala o controlador nela.

local StarterGui = game:GetService("StarterGui")
local gui = StarterGui:FindFirstChild("UIPack")

if not gui or not gui:IsA("ScreenGui") then
    error("[UIPack] Não encontrei StarterGui.UIPack (ScreenGui). A interface precisa estar no StarterGui antes de executar.")
end

local old = gui:FindFirstChild("UIPackController")
if old then old:Destroy() end

local controller = Instance.new("LocalScript")
controller.Name = "UIPackController"
controller.Source = [==[
-- UIPackController: anima os botões e alterna as janelas já existentes.
local TweenService = game:GetService("TweenService")
local gui = script.Parent

local HOVER_SCALE = 1.06
local PRESS_SCALE = 0.94
local TWEEN_HOVER = TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local TWEEN_PRESS = TweenInfo.new(0.07, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local function getScale(button)
    local scale = button:FindFirstChildOfClass("UIScale")
    if not scale then
        scale = Instance.new("UIScale")
        scale.Scale = 1
        scale.Parent = button
    end
    return scale
end

local function tweenScale(scale, value, info)
    TweenService:Create(scale, info, {Scale = value}):Play()
end

local function cleanTargetName(name)
    name = name:gsub("Button$", ""):gsub("Btn$", ""):gsub("^Open", ""):gsub("^Show", "")
    return name
end

local function findWindow(button)
    local wanted = cleanTargetName(button.Name):lower()
    if wanted == "" then return nil end

    local candidates = {}
    for _, obj in gui:GetDescendants() do
        if obj ~= button and (obj:IsA("Frame") or obj:IsA("ScrollingFrame")) then
            local n = obj.Name:lower()
            if n == wanted or n == wanted .. "window" or n == wanted .. "frame"
                or n == wanted .. "screen" or n == "window" .. wanted then
                table.insert(candidates, obj)
            end
        end
    end

    -- Prioriza correspondência exata e evita abrir um Frame interno.
    for _, obj in candidates do
        if obj.Name:lower() == wanted then return obj end
    end
    return candidates[1]
end

local openedWindow
local function connectButton(button)
    if button:GetAttribute("UIPackControllerBound") then return end
    button:SetAttribute("UIPackControllerBound", true)

    local scale = getScale(button)
    local baseSize = button.Size

    button.MouseEnter:Connect(function()
        tweenScale(scale, HOVER_SCALE, TWEEN_HOVER)
    end)
    button.MouseLeave:Connect(function()
        tweenScale(scale, 1, TWEEN_HOVER)
    end)
    button.MouseButton1Down:Connect(function()
        tweenScale(scale, PRESS_SCALE, TWEEN_PRESS)
    end)
    button.MouseButton1Up:Connect(function()
        tweenScale(scale, HOVER_SCALE, TWEEN_HOVER)
    end)

    button.Activated:Connect(function()
        local target = findWindow(button)
        if not target then return end

        if openedWindow == target and target.Visible then
            target.Visible = false
            openedWindow = nil
            return
        end

        -- Fecha apenas outras janelas de primeiro nível; não esconde HUDs e botões.
        for _, obj in gui:GetChildren() do
            if obj ~= target and (obj:IsA("Frame") or obj:IsA("ScrollingFrame")) then
                if obj.Visible and obj.Name:lower():find("window", 1, true) then
                    obj.Visible = false
                end
            end
        end

        target.Visible = true
        openedWindow = target
    end)
end

for _, obj in gui:GetDescendants() do
    if obj:IsA("TextButton") or obj:IsA("ImageButton") then
        connectButton(obj)
    end
end

gui.DescendantAdded:Connect(function(obj)
    if obj:IsA("TextButton") or obj:IsA("ImageButton") then
        task.defer(connectButton, obj)
    end
end)

print("[UIPack] Controlador iniciado: animações e abertura de janelas conectadas.")
]==]
controller.Parent = gui

print("[UIPack] UIPackController criado em StarterGui > UIPack.")
print("[UIPack] A interface existente foi preservada; entre em Play para testar os cliques.")
