-- UIPack - Instalador pela Command Bar
-- Execute no Roblox Studio com o jogo aberto em modo de edição.
-- O instalador baixa Ui.lua da branch main e instala como LocalScript,
-- pois LocalPlayer e a interface precisam executar no cliente.

local HttpService = game:GetService("HttpService")
local StarterPlayer = game:GetService("StarterPlayer")
local StarterPlayerScripts = StarterPlayer:WaitForChild("StarterPlayerScripts")

local URL = "https://raw.githubusercontent.com/DuckkkMan/Roblox/main/Ui.lua"
local SCRIPT_NAME = "UIPackClient"

if not HttpService.HttpEnabled then
    error("[UIPack] Ative Game Settings > Security > Allow HTTP Requests e execute novamente.")
end

local ok, source = pcall(function()
    return HttpService:GetAsync(URL)
end)

if not ok then
    error("[UIPack] Não foi possível baixar Ui.lua do GitHub: " .. tostring(source))
end

if type(source) ~= "string" or #source < 1000 then
    error("[UIPack] O conteúdo baixado parece inválido. Nenhuma alteração foi feita.")
end

-- Valida dependências existentes antes de instalar.
local replicatedStorage = game:GetService("ReplicatedStorage")
local pack = replicatedStorage:FindFirstChild("UIPack")
if not pack then
    error("[UIPack] Não encontrei ReplicatedStorage.UIPack.")
end

local config = pack:FindFirstChild("Config")
local remotes = pack:FindFirstChild("Remotes")
if not config or not config:IsA("ModuleScript") then
    error("[UIPack] Não encontrei o ModuleScript ReplicatedStorage.UIPack.Config.")
end
if not remotes then
    error("[UIPack] Não encontrei ReplicatedStorage.UIPack.Remotes.")
end

local action = remotes:FindFirstChild("Action")
local push = remotes:FindFirstChild("Push")
if not action or not action:IsA("RemoteFunction") then
    error("[UIPack] Remotes.Action precisa ser um RemoteFunction.")
end
if not push or not push:IsA("RemoteEvent") then
    error("[UIPack] Remotes.Push precisa ser um RemoteEvent.")
end

-- Remove apenas a instalação anterior criada por este instalador.
local previous = StarterPlayerScripts:FindFirstChild(SCRIPT_NAME)
if previous then
    previous:Destroy()
end

local client = Instance.new("LocalScript")
client.Name = SCRIPT_NAME
client.Source = source
client.Parent = StarterPlayerScripts

print("[UIPack] Instalação concluída! Ui.lua foi colocado em StarterPlayerScripts como LocalScript.")
print("[UIPack] Pressione Play para testar a interface.")
