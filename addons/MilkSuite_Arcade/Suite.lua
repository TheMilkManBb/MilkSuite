-- Hooks the hidden arcade into MilkSuite. It has no tab and no chat command:
-- the core's settings window opens it (click the MilkSuite title 5 times, or /milk moo).
local _, A = ...
local Suite = MilkSuite
local ns = Suite:Module("arcade", { title = "Extras", icon = "Interface\\Icons\\INV_Drink_Milk_01", hidden = true })
ns.Toggle = function() return A.Toggle() end
ns.AfterImport = function() A.SetUpDB() end
