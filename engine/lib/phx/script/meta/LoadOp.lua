-- AUTO GENERATED. DO NOT MODIFY!
---@meta

-- What a pass does with an attachment's previous contents at begin.
---@enum LoadOp
LoadOp = {
    -- Keep the existing contents.
    Load = 0,
    -- Clear to the attachment's clear value.
    Clear = 1,
    -- Contents are undefined; the pass overwrites every pixel it reads back.
    DontCare = 2,
}
