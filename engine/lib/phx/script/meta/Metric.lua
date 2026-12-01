-- AUTO GENERATED. DO NOT MODIFY!
---@meta

---@enum Metric
Metric = {
    None = 0,
    DrawCalls = 1,
    Immediate = 2,
    PolysDrawn = 3,
    TrisDrawn = 4,
    VertsDrawn = 5,
    Flush = 6,
    FBOSwap = 7,
    SIZE = 8,
}

---@param this Metric
---@return integer
function Metric.Get(this) end

---@param this Metric
---@return string?
function Metric.GetName(this) end
