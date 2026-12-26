---@class (exact) Cache
---@field Clear fun()
---@field OnShaderReload fun(fn: fun(shader: Shader, changed: table<string, boolean>): table<string, boolean>|nil)
---@field ReloadShader fun(key: string): boolean
---@field ReloadShaders fun(): integer, integer
---@field File fun(path: string): string|nil
---@field Font fun(name: string, size: number): Font
---@field Shader fun(vs: string, fs: string): Shader
---@field WatchShader fun(key: string): boolean
---@field GetShader fun(key: string): Shader|nil
---@field GetShaderKeys fun(): string[]
---@field GetShaderInfo fun(key: string): { vsPath: string, fsPath: string }|nil
---@field Texture fun(name: string, filtered?: boolean, srgb?: boolean, rg8?: boolean): Tex2D
---@field ReleaseTexture fun(name: string): boolean
local Cache    = {}

---@type table<string, string>
local files    = {}
-- by name, then display density (thousandths), then size
---@type table<string, table<integer, table<integer, Font>>>
local fonts    = {}
---@type table<string, Shader>
local shaders  = {}
---@type table<string, Tex2D>
local textures = {}

-- Track shader key -> {vsPath, fsPath} so already-cached shaders (many are
-- loaded eagerly at `require`-time, e.g. via MaterialDefs, before
-- ShaderHotReload:init() runs) can be registered with the watcher later.
---@type table<string, { vsPath: string, fsPath: string }>
local shaderInfo = {}

--- Forget everything cached. Shaders and textures have no `free`: the garbage
--- collector frees each once nothing else uses it.
function Cache.Clear()
    fonts = {}
    shaders = {}
    shaderInfo = {}
    textures = {}
end

-- Functions called after a shader was reloaded from disk (see Cache.OnShaderReload).
---@type (fun(shader: Shader, changed: table<string, boolean>): table<string, boolean>|nil)[]
local reloadHooks = {}

--- Register `fn(shader, changed)`, called after a cached shader was reloaded
--- successfully. `changed` is the set of uniform block names whose layout
--- (`shader:blockHash`) differs from before (empty when only the code changed);
--- the function returns the set of block names it took care of. Whatever
--- changed and nobody handled is reported: LuaJIT types made from such a block
--- before the reload are stale.
---@param fn fun(shader: Shader, changed: table<string, boolean>): table<string, boolean>|nil
function Cache.OnShaderReload(fn)
    table.insert(reloadHooks, fn)
end

---@param shader Shader
---@return table<string, integer> layout hash by uniform block name
local function blockHashes(shader)
    ---@type table<string, integer>
    local hashes = {}
    for name in ffi.string(shader:blockNames()):gmatch('[^\n]+') do
        hashes[name] = shader:blockHash(name)
    end
    return hashes
end

--- Reload one cached shader (`'vs:fs'`) from disk and let the reload hooks
--- bring everything that was made from it up to date. On a compile error the
--- old shader stays in use and the error is queued for the overlay.
---@param key string
---@return boolean ok
function Cache.ReloadShader(key)
    local shader = shaders[key]
    if not shader then return false end

    local before = blockHashes(shader)
    if not shader:reload() then return false end
    local after = blockHashes(shader)

    ---@type table<string, boolean>
    local changed = {}
    for name, hash in pairs(after) do
        if before[name] ~= hash then changed[name] = true end
    end
    for name in pairs(before) do
        if after[name] == nil then changed[name] = true end
    end

    ---@type table<string, boolean>
    local handled = {}
    for _, hook in ipairs(reloadHooks) do
        ---@type boolean, table<string, boolean>|string|nil
        local ok, result = pcall(hook, shader, changed)
        if not ok then
            Log.Warn("Shader '%s' reloaded, but a reload hook failed: %s", key, tostring(result))
        elseif result then
            ---@cast result -string
            for name in pairs(result) do handled[name] = true end
        end
    end
    for name in pairs(changed) do
        if not handled[name] then
            Log.Warn("Shader '%s': the layout of uniform block <%s> changed; types made from it before the reload are stale",
                key, name)
        end
    end
    return true
end

--- Hot-reload all cached shaders from disk.
--- Returns the number of shaders successfully reloaded.
---@return integer reloaded, integer failed
function Cache.ReloadShaders()
    local count = 0
    local failed = 0
    local keys = Cache.GetShaderKeys()
    for _, key in ipairs(keys) do
        if Cache.ReloadShader(key) then
            count = count + 1
        else
            failed = failed + 1
        end
    end
    Log.Info("Shader hot-reload: %d reloaded, %d failed", count, failed)
    return count, failed
end

---@param path string
---@return string|nil
function Cache.File(path)
    if not File.Exists(path) then return nil end
    if files[path] then return files[path] end
    local f = io.open(path, 'rb')
    if not f then
        Log.Error('Failed to open file <%s> for reading', path)
        return nil
    end
    local self = f:read('*a')
    f:close()
    files[path] = self
    return self
end

--- A font at a size, for this display's density. Asked for by every text
--- drawn, every frame, so finding one makes no garbage.
---@param name string
---@param size number
---@return Font
function Cache.Font(name, size)
    local px = math.floor(size)
    local rawScale = (Window and Window.scaleFactor) and Window:scaleFactor() or 1.0
    local density = math.max(1.0, rawScale)
    local densityKey = math.floor(density * 1000.0 + 0.5)
    local byDensity = fonts[name]
    if not byDensity then
        byDensity = {}
        fonts[name] = byDensity
    end
    local bySize = byDensity[densityKey]
    if not bySize then
        bySize = {}
        byDensity[densityKey] = bySize
    end
    local self = bySize[px]
    if self then return self end
    self = Font.Load(name, px, densityKey / 1000.0)
    bySize[px] = self
    return self
end

---@param vs string
---@param fs string
---@return Shader
function Cache.Shader(vs, fs)
    local key = vs .. ':' .. fs
    local self = shaders[key]
    if self then return self end

    local vsPath = 'vertex/' .. vs
    local fsPath = 'fragment/' .. fs
    self = Shader.Load(vsPath, fsPath)
    shaders[key] = self
    shaderInfo[key] = { vsPath = vsPath, fsPath = fsPath }

    if ShaderWatcher and ShaderWatcher.IsActive() then Cache.WatchShader(key) end

    return self
end

--- Have the watcher reload a cached shader when its files change. One whose
--- files are missing (it draws as the error shader) is not watched.
---@param key string
---@return boolean watched
function Cache.WatchShader(key)
    local info = shaderInfo[key]
    if not info or not Resource.Exists(ResourceType.Shader, info.vsPath)
        or not Resource.Exists(ResourceType.Shader, info.fsPath) then
        return false
    end
    ShaderWatcher.Register(key, Resource.GetPath(ResourceType.Shader, info.vsPath),
        Resource.GetPath(ResourceType.Shader, info.fsPath))
    return true
end

--- Look up an already-cached shader by its canonical `vs:fs` key.
--- Used by ShaderHotReload to reload the exact Shader object in place.
---@param key string
---@return Shader|nil
function Cache.GetShader(key)
    return shaders[key]
end

--- All currently-cached shader keys ('vs:fs').
--- Used by ShaderHotReload to catch up shaders that were cached before the
--- watcher was initialized.
---@return string[]
function Cache.GetShaderKeys()
    ---@type string[]
    local keys = {}
    for key in pairs(shaders) do
        table.insert(keys, key)
    end
    return keys
end

--- {vsPath, fsPath} for a cached shader key, or nil.
---@param key string
---@return { vsPath: string, fsPath: string }|nil
function Cache.GetShaderInfo(key)
    return shaderInfo[key]
end

---@param name string
---@param filtered? boolean
---@param srgb? boolean
---@param rg8? boolean
---@return Tex2D
function Cache.Texture(name, filtered, srgb, rg8)
    local key = rg8 and (name .. ":rg8") or (srgb and (name .. ":srgb") or name)
    local self = textures[key]
    if self then return self end
    if rg8 then
        self = Tex2D.LoadRg8(name)
    elseif srgb then
        self = Tex2D.LoadSrgb(name)
    else
        self = Tex2D.Load(name)
    end
    textures[key] = self
    if filtered then
        -- Mip chain only: the filter and wrap mode belong to the sampler the user binds.
        self:genMipmap()
    end
    return self
end

--- Forget a single cached texture by name; the garbage collector frees it once
--- nothing else uses it.
---@param name string
---@return boolean released
function Cache.ReleaseTexture(name)
    if not textures[name] then return false end
    textures[name] = nil
    return true
end

return Cache
