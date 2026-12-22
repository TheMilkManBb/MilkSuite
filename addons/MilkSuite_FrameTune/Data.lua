-- FrameTune: catalog of the graphics settings the addon knows about.
--
-- Every entry is checked against your client when the addon loads. A setting
-- your build does not have is shown greyed out as "not in this build", so a
-- wrong guess here never breaks anything. Ranges are the addon's guesses for
-- the slider; the client clamps anything out of range and FrameTune reads the
-- value back after each change, so what you see is what the game accepted.

local _ = ...
local Suite = MilkSuite   -- the core addon (loads first: ## Dependencies)
local FT = Suite:Module("frametune")

local LMH   = { "Low", "Fair", "Good", "High", "Ultra", "Ultra High" }
local DLGHU = { "Disabled", "Low", "Good", "High", "Ultra" }
local TEN   = { "1", "2", "3", "4", "5", "6", "7", "8", "9", "10" }

local function names(list, first, last)
  local t = {}
  for i = first, last do t[i] = list[i - first + 1] end
  return t
end

-- kind: "level" (named steps), "slider" (number), "check" (0/1), "number" (free text)
-- cost: how much FPS this setting tends to cost at high values (0 none .. 3 heavy)
-- cpu:  true when the cost is mostly CPU (busy cities, raids, lots of players)
-- raid: the matching Raid & Battleground setting
-- restart / reload: the client only applies it after a restart or /reload
FT.SECTIONS = {
  {
    key = "display", title = "Display",
    desc = "Resolution scale, sync and frame-rate limits. These mirror the Display and Advanced pages of the game's own options.",
    items = {
      { cvar = "renderScale", label = "Render scale", kind = "slider", min = 0.5, max = 2.0, step = 0.05, pct = true, cost = 3,
        tip = "Draws the 3D world at this fraction of your resolution. Below 100% is the single biggest FPS gain when your graphics card is the limit; the UI stays sharp." },
      { cvar = "ResampleQuality", label = "Resample quality", kind = "level", min = 0, max = 3,
        names = names({ "Point", "Bilinear", "Bicubic", "FidelityFX SR" }, 0, 3), cost = 1,
        tip = "How the scaled 3D image is stretched back to your screen. Matters only when render scale is not 100%." },
      { cvar = "vsync", label = "Vertical sync", kind = "check", cost = 1,
        tip = "Syncs frames to your monitor. Stops tearing, but if you can't hold your refresh rate the frame rate can drop in big steps (for example 60 to 30)." },
      { cvar = "LowLatencyMode", label = "Low latency mode", kind = "level", min = 0, max = 3,
        names = names({ "None", "Built-in", "Reflex", "Reflex + Boost" }, 0, 3),
        tip = "Reduces input delay. Reflex needs an NVIDIA card." },
      { cvar = "gxTripleBuffer", label = "Triple buffering", kind = "check", restart = true,
        tip = "Smoother with vertical sync on, at the cost of a little input delay." },
      { cvar = "ffxAntiAliasingMode", label = "Image-based anti-aliasing", kind = "level", min = 0, max = 3,
        names = names({ "None", "FXAA Low", "FXAA High", "CMAA" }, 0, 3), cost = 1,
        tip = "Smooths jagged edges after the frame is drawn. Cheap compared with multisampling." },
      { cvar = "textureFilteringMode", label = "Texture filtering", kind = "level", min = 0, max = 5,
        names = names({ "Bilinear", "Trilinear", "2x Anisotropic", "4x Anisotropic", "8x Anisotropic", "16x Anisotropic" }, 0, 5), cost = 1,
        tip = "Keeps textures sharp at an angle (roads, floors). Almost free on modern cards." },
      { cvar = "useMaxFPS", label = "Limit foreground FPS", kind = "check",
        tip = "Turns the foreground frame-rate cap on or off." },
      { cvar = "maxFPS", label = "Max foreground FPS", kind = "slider", min = 8, max = 500, step = 1,
        tip = "Frame-rate cap while the game is the active window. Capping just under your monitor's refresh rate gives smooth, cool, quiet play." },
      { cvar = "useMaxFPSBk", label = "Limit background FPS", kind = "check",
        tip = "Turns the background frame-rate cap on or off." },
      { cvar = "maxFPSBk", label = "Max background FPS", kind = "slider", min = 8, max = 300, step = 1,
        tip = "Frame-rate cap while you are tabbed out. 30 saves power and heat." },
      { cvar = "useTargetFPS", label = "Use target FPS", kind = "check",
        tip = "Lets the game itself lower view distance when FPS drops under the target below." },
      { cvar = "targetFPS", label = "Target FPS (game)", kind = "slider", min = 8, max = 200, step = 1,
        tip = "The game's own target for 'Use target FPS'. FrameTune's Auto tab has its own, finer target." },
      { cvar = "Gamma", label = "Gamma", kind = "slider", min = 0.3, max = 2.8, step = 0.05 },
      { cvar = "Contrast", label = "Contrast", kind = "slider", min = 0, max = 100, step = 1 },
      { cvar = "Brightness", label = "Brightness", kind = "slider", min = 0, max = 100, step = 1 },
    },
  },
  {
    key = "graphics", title = "Graphics",
    desc = "The base graphics quality settings, same as the game's Graphics page. Moving the overall quality preset changes all of the others.",
    items = {
      { cvar = "graphicsQuality", label = "Overall quality preset", kind = "level", min = 1, max = 10, names = names(TEN, 1, 10), preset = true,
        tip = "The game's 1 to 10 quality slider. Changing it overwrites every setting below." },
      { cvar = "graphicsShadowQuality", raid = "raidGraphicsShadowQuality", label = "Shadow quality", kind = "level", min = 0, max = 5, names = names(LMH, 0, 5), cost = 3,
        tip = "Shadow resolution and range. One of the most expensive settings, on both the CPU and the graphics card." },
      { cvar = "graphicsLiquidDetail", raid = "raidGraphicsLiquidDetail", label = "Liquid detail", kind = "level", min = 0, max = 3, names = names(LMH, 0, 3), cost = 2,
        tip = "Water reflections and refraction. Costly near water." },
      { cvar = "graphicsParticleDensity", raid = "raidGraphicsParticleDensity", label = "Particle density", kind = "level", min = 0, max = 5, names = names(LMH, 0, 5), cost = 2, cpu = true,
        tip = "How many particles spells and effects spawn. Big cost in raids and battlegrounds." },
      { cvar = "graphicsSSAO", raid = "raidGraphicsSSAO", label = "Ambient occlusion", kind = "level", min = 0, max = 4, names = names(DLGHU, 0, 4), cost = 3,
        tip = "Soft contact shadows in corners and creases. Expensive on the graphics card, subtle to the eye." },
      { cvar = "graphicsDepthEffects", raid = "raidGraphicsDepthEffects", label = "Depth effects", kind = "level", min = 0, max = 3, names = names(DLGHU, 0, 3), cost = 1,
        tip = "Heat haze, depth of field and similar effects." },
      { cvar = "graphicsComputeEffects", raid = "raidGraphicsComputeEffects", label = "Compute effects", kind = "level", min = 0, max = 4, names = names(DLGHU, 0, 4), cost = 2,
        tip = "Volumetric fog and other compute-shader effects." },
      { cvar = "graphicsOutlineMode", raid = "raidGraphicsOutlineMode", label = "Outline mode", kind = "level", min = 0, max = 2, names = names({ "Disabled", "Good", "High" }, 0, 2), cost = 1,
        tip = "Outlines around your target and quest objects." },
      { cvar = "graphicsTextureResolution", raid = "raidGraphicsTextureResolution", label = "Texture resolution", kind = "level", min = 0, max = 2, names = names({ "Low", "Fair", "High" }, 0, 2), cost = 1,
        tip = "Texture sharpness. Mostly uses video memory; lower it only if your card has little memory." },
      { cvar = "graphicsSpellDensity", raid = "raidGraphicsSpellDensity", label = "Spell density", kind = "level", min = 0, max = 5,
        names = names({ "Essential", "Some", "Half", "Most", "Dynamic", "Everything" }, 0, 5), cost = 2, cpu = true,
        tip = "How many other players' spell effects are drawn. Lowering this is the best fix for big-fight FPS drops." },
      { cvar = "graphicsProjectedTextures", raid = "raidGraphicsProjectedTextures", label = "Projected textures", kind = "check", cost = 1,
        tip = "Ground markings from spells such as area effects. Keep this on in raids: it shows the things you must not stand in." },
      { cvar = "graphicsViewDistance", raid = "raidGraphicsViewDistance", label = "View distance", kind = "level", min = 0, max = 9, names = names(TEN, 0, 9), cost = 3, cpu = true,
        tip = "How far the world is drawn. Expensive outdoors and when flying." },
      { cvar = "graphicsEnvironmentDetail", raid = "raidGraphicsEnvironmentDetail", label = "Environment detail", kind = "level", min = 0, max = 9, names = names(TEN, 0, 9), cost = 2, cpu = true,
        tip = "How far detailed objects (trees, rocks, buildings) are drawn." },
      { cvar = "graphicsGroundClutter", raid = "raidGraphicsGroundClutter", label = "Ground clutter", kind = "level", min = 0, max = 9, names = names(TEN, 0, 9), cost = 2,
        tip = "Grass and small plants. The Console extras tab has finer control (density and distance)." },
    },
  },
  {
    key = "raid", title = "Raid & BG",
    desc = "A second set of graphics settings used only in raids and battlegrounds. FrameTune shows the game's raid settings here whether or not the game's menu offers them.",
    items = {
      { cvar = "RAIDsettingsEnabled", label = "Use raid & battleground settings", kind = "check",
        tip = "When on, the game switches to the settings below inside raids and battlegrounds, so you can keep the open world pretty and raids smooth." },
      { cvar = "raidGraphicsQuality", label = "Raid quality preset", kind = "level", min = 1, max = 10, names = names(TEN, 1, 10), preset = true },
      { cvar = "raidGraphicsShadowQuality", label = "Shadow quality", kind = "level", min = 0, max = 5, names = names(LMH, 0, 5), cost = 3 },
      { cvar = "raidGraphicsLiquidDetail", label = "Liquid detail", kind = "level", min = 0, max = 3, names = names(LMH, 0, 3), cost = 2 },
      { cvar = "raidGraphicsParticleDensity", label = "Particle density", kind = "level", min = 0, max = 5, names = names(LMH, 0, 5), cost = 2, cpu = true },
      { cvar = "raidGraphicsSSAO", label = "Ambient occlusion", kind = "level", min = 0, max = 4, names = names(DLGHU, 0, 4), cost = 3 },
      { cvar = "raidGraphicsDepthEffects", label = "Depth effects", kind = "level", min = 0, max = 3, names = names(DLGHU, 0, 3), cost = 1 },
      { cvar = "raidGraphicsComputeEffects", label = "Compute effects", kind = "level", min = 0, max = 4, names = names(DLGHU, 0, 4), cost = 2 },
      { cvar = "raidGraphicsOutlineMode", label = "Outline mode", kind = "level", min = 0, max = 2, names = names({ "Disabled", "Good", "High" }, 0, 2), cost = 1 },
      { cvar = "raidGraphicsTextureResolution", label = "Texture resolution", kind = "level", min = 0, max = 2, names = names({ "Low", "Fair", "High" }, 0, 2), cost = 1 },
      { cvar = "raidGraphicsSpellDensity", label = "Spell density", kind = "level", min = 0, max = 5,
        names = names({ "Essential", "Some", "Half", "Most", "Dynamic", "Everything" }, 0, 5), cost = 2, cpu = true },
      { cvar = "raidGraphicsProjectedTextures", label = "Projected textures", kind = "check", cost = 1 },
      { cvar = "raidGraphicsViewDistance", label = "View distance", kind = "level", min = 0, max = 9, names = names(TEN, 0, 9), cost = 3, cpu = true },
      { cvar = "raidGraphicsEnvironmentDetail", label = "Environment detail", kind = "level", min = 0, max = 9, names = names(TEN, 0, 9), cost = 2, cpu = true },
      { cvar = "raidGraphicsGroundClutter", label = "Ground clutter", kind = "level", min = 0, max = 9, names = names(TEN, 0, 9), cost = 2 },
    },
  },
  {
    key = "console", title = "Console extras",
    desc = "Hidden settings that the game's menu leaves out and that you would otherwise type into the console. Values outside the game's limits are clamped by the client.",
    items = {
      { cvar = "groundEffectDensity", label = "Grass density", kind = "slider", min = 16, max = 256, step = 8, cost = 2,
        tip = "How thick grass and ground plants grow. The menu's ground clutter slider moves this and the distance together." },
      { cvar = "groundEffectDist", label = "Grass draw distance", kind = "slider", min = 0, max = 320, step = 5, cost = 2,
        tip = "How far away grass is drawn, in yards." },
      { cvar = "groundEffectAnimation", label = "Grass sways in the wind", kind = "check", cost = 1 },
      { cvar = "farclip", label = "Far clip (max draw distance)", kind = "slider", min = 185, max = 10000, step = 25, cost = 3, cpu = true,
        tip = "The farthest distance anything is drawn. View distance sets this; you can push it further here." },
      { cvar = "horizonStart", label = "Horizon start", kind = "slider", min = 200, max = 10000, step = 50, cost = 2,
        tip = "Where low-detail distant terrain begins." },
      { cvar = "terrainLodDist", label = "Terrain detail distance", kind = "slider", min = 100, max = 1000, step = 10, cost = 2 },
      { cvar = "wmoLodDist", label = "Building detail distance", kind = "slider", min = 100, max = 1000, step = 10, cost = 2 },
      { cvar = "entityLodDist", label = "Creature detail distance", kind = "slider", min = 0, max = 100, step = 1, cost = 2, cpu = true },
      { cvar = "lodObjectCullSize", label = "Small object cull size", kind = "slider", min = 0, max = 100, step = 1, cost = 1,
        tip = "Objects smaller than this disappear at range. Higher = fewer objects = more FPS." },
      { cvar = "lodObjectFadeScale", label = "Object fade distance scale", kind = "slider", min = 0, max = 300, step = 5, cost = 1 },
      { cvar = "particleDensity", label = "Particle density (fine)", kind = "slider", min = 10, max = 100, step = 1, cost = 2, cpu = true,
        tip = "Exact particle amount in percent. The menu setting only offers a few steps." },
      { cvar = "particleMTDensity", label = "Multithreaded particle density", kind = "slider", min = 10, max = 100, step = 1, cost = 2, cpu = true },
      { cvar = "weatherDensity", label = "Weather density", kind = "level", min = 0, max = 3, names = names({ "Off", "Light", "Medium", "Full" }, 0, 3), cost = 1,
        tip = "Rain and snow. Turning this down helps FPS in stormy zones." },
      { cvar = "volumeFogLevel", label = "Volumetric fog", kind = "level", min = 0, max = 3, names = names({ "Off", "Low", "Medium", "High" }, 0, 3), cost = 2 },
      { cvar = "sunShafts", label = "Sun shafts", kind = "level", min = 0, max = 2, names = names({ "Off", "Low", "High" }, 0, 2), cost = 1 },
      { cvar = "shadowSoft", label = "Soft shadows", kind = "check", cost = 1 },
      { cvar = "worldBaseMip", label = "World texture sharpness", kind = "level", min = 0, max = 3, names = names({ "Sharpest", "Sharp", "Soft", "Softest" }, 0, 3), cost = 1,
        tip = "Texture detail bias for the world. Higher numbers save video memory." },
      { cvar = "componentTextureLevel", label = "Character texture detail", kind = "level", min = 0, max = 9, names = names(TEN, 0, 9), cost = 1, reload = true },
      { cvar = "physicsLevel", label = "Cloth & physics", kind = "level", min = 0, max = 2, names = names({ "Off", "Player only", "Everyone" }, 0, 2), cost = 1, cpu = true },
      { cvar = "ffxGlow", label = "Fullscreen glow", kind = "check", cost = 1 },
      { cvar = "ffxDeath", label = "Death screen effect", kind = "check" },
      { cvar = "ffxNether", label = "Nether/invisibility screen effect", kind = "check" },
      { cvar = "cameraFov", label = "Field of view", kind = "slider", min = 50, max = 90, step = 1, cost = 1 },
      { cvar = "cameraDistanceMaxZoomFactor", label = "Max camera zoom out", kind = "slider", min = 1, max = 2.6, step = 0.1 },
    },
  },
}

-- Quick lookup by CVar name
FT.ITEMS = {}
for _, sec in ipairs(FT.SECTIONS) do
  for _, it in ipairs(sec.items) do
    if not FT.ITEMS[it.cvar] then FT.ITEMS[it.cvar] = it end
    it.section = it.section or sec.key
  end
end

-- What the auto tuner may lower, in the order it lowers them: the most FPS
-- for the least visual loss first. `floor` is the lowest it will ever go on
-- its own (you can change each floor on the Auto tab). `stepBy` is how far
-- one step moves a slider setting.
FT.LADDER = {
  { cvar = "graphicsSSAO",            floor = 0 },
  { cvar = "graphicsShadowQuality",   floor = 1 },
  { cvar = "graphicsSpellDensity",    floor = 2 },
  { cvar = "graphicsParticleDensity", floor = 1 },
  { cvar = "graphicsLiquidDetail",    floor = 1 },
  { cvar = "graphicsComputeEffects",  floor = 0 },
  { cvar = "graphicsDepthEffects",    floor = 0 },
  { cvar = "graphicsGroundClutter",   floor = 2 },
  { cvar = "graphicsEnvironmentDetail", floor = 3 },
  { cvar = "graphicsViewDistance",    floor = 3 },
  { cvar = "renderScale",             floor = 0.75, stepBy = 0.05 },
}

-- Presets shown on the Profiles tab. Values a client lacks are skipped.
FT.PRESETS = {
  { name = "Max FPS (raids)", values = {
    graphicsShadowQuality = 1, graphicsSSAO = 0, graphicsParticleDensity = 1, graphicsSpellDensity = 1,
    graphicsLiquidDetail = 1, graphicsComputeEffects = 0, graphicsDepthEffects = 0, graphicsViewDistance = 3,
    graphicsEnvironmentDetail = 3, graphicsGroundClutter = 1, renderScale = 1, weatherDensity = 0 } },
  { name = "Balanced", values = {
    graphicsShadowQuality = 2, graphicsSSAO = 1, graphicsParticleDensity = 3, graphicsSpellDensity = 4,
    graphicsLiquidDetail = 2, graphicsComputeEffects = 1, graphicsDepthEffects = 1, graphicsViewDistance = 6,
    graphicsEnvironmentDetail = 6, graphicsGroundClutter = 5, renderScale = 1 } },
  { name = "Scenery (screenshots)", values = {
    graphicsShadowQuality = 5, graphicsSSAO = 4, graphicsParticleDensity = 5, graphicsSpellDensity = 5,
    graphicsLiquidDetail = 3, graphicsComputeEffects = 4, graphicsDepthEffects = 3, graphicsViewDistance = 9,
    graphicsEnvironmentDetail = 9, graphicsGroundClutter = 9, groundEffectDensity = 256, groundEffectDist = 320,
    textureFilteringMode = 5, weatherDensity = 3 } },
}
