-- Manual LuaLS type definitions for FFI math structs & hand-written ffi_ext extensions.
-- Kept in meta_manual/ so luajit_ffi_gen never overwrites them; LuaLS merges these
-- with auto-generated definitions in engine/lib/phx/script/meta/.

---@meta

--------------------------------------------------------------------------------
-- Vec2 types (Vec2f, Vec2d, Vec2i, Vec2u)

---@class Vec2Base
---@field public x number
---@field public y number
---@field public clone fun(self: self): self
---@field public iadd fun(self: self, b: self)
---@field public idiv fun(self: self, b: self)
---@field public idivs fun(self: self, s: number)
---@field public divs fun(self: self, s: number): self
---@field public imadds fun(self: self, b: self, s: number)
---@field public imul fun(self: self, b: self)
---@field public imuls fun(self: self, s: number)
---@field public muls fun(self: self, s: number): self
---@field public isub fun(self: self, b: self)
---@field public abs fun(self: self): self
---@field public clamp fun(self: self, lower: self, upper: self): self
---@field public iclampLength fun(self: self, clamp: number)
---@field public clampLength fun(self: self, clamp: number): self
---@field public distance fun(self: self, b: self): number
---@field public distanceSquared fun(self: self, b: self): number
---@field public dot fun(self: self, b: self): number
---@field public approximatelyEqual fun(self: self, b: self): boolean
---@field public equal fun(self: self, b: self): boolean
---@field public isZero fun(self: self): boolean
---@field public length fun(self: self): number
---@field public lengthSquared fun(self: self): number
---@field public ilerp fun(self: self, b: self, t: number)
---@field public lerp fun(self: self, b: self, t: number): self
---@field public lerpv fun(self: self, b: self, t: self): self
---@field public inormalize fun(self: self)
---@field public normalize fun(self: self): self
---@field public iscale fun(self: self, s: number)
---@field public scale fun(self: self, s: number): self
---@field public toVec2i fun(self: self): Vec2i
---@field public toVec2f fun(self: self): Vec2f
---@field public toVec2d fun(self: self): Vec2d
---@field public toVec3i fun(self: self): Vec3i
---@field public toVec3f fun(self: self): Vec3f
---@field public toVec3d fun(self: self): Vec3d
---@field public toVec4i fun(self: self): Vec4i
---@field public toVec4f fun(self: self): Vec4f
---@field public toVec4d fun(self: self): Vec4d

---@class Vec2f : Vec2Base
---@operator add(Vec2f|number): Vec2f
---@operator sub(Vec2f|number): Vec2f
---@operator mul(Vec2f|number): Vec2f
---@operator div(Vec2f|number): Vec2f
---@operator pow(Vec2f): Vec2f
---@operator unm: Vec2f
---@overload fun(x?: number, y?: number): Vec2f
Vec2f = {}
---@return Vec2f
function Vec2f.Identity() end

---@class Vec2d : Vec2Base
---@operator add(Vec2d|number): Vec2d
---@operator sub(Vec2d|number): Vec2d
---@operator mul(Vec2d|number): Vec2d
---@operator div(Vec2d|number): Vec2d
---@operator pow(Vec2d): Vec2d
---@operator unm: Vec2d
---@overload fun(x?: number, y?: number): Vec2d
Vec2d = {}
---@return Vec2d
function Vec2d.Identity() end

---@class Vec2i : Vec2Base
---@operator add(Vec2i|number): Vec2i
---@operator sub(Vec2i|number): Vec2i
---@operator mul(Vec2i|number): Vec2i
---@operator div(Vec2i|number): Vec2i
---@operator pow(Vec2i): Vec2i
---@operator unm: Vec2i
---@overload fun(x?: integer, y?: integer): Vec2i
Vec2i = {}
---@return Vec2i
function Vec2i.Identity() end

---@class Vec2u : Vec2Base
---@overload fun(x?: integer, y?: integer): Vec2u
Vec2u = {}

--------------------------------------------------------------------------------
-- Vec3 types (Vec3f, Vec3d, Vec3i, Vec3u) & Position

---@class Vec3Base
---@field public x number
---@field public y number
---@field public z number
---@field public clone fun(self: self): self
---@field public iadd fun(self: self, b: self)
---@field public iadds fun(self: self, s: number)
---@field public idiv fun(self: self, b: self)
---@field public idivs fun(self: self, s: number)
---@field public divs fun(self: self, s: number): self
---@field public imadds fun(self: self, b: self, s: number)
---@field public imul fun(self: self, b: self)
---@field public imuls fun(self: self, s: number)
---@field public muls fun(self: self, s: number): self
---@field public isub fun(self: self, b: self)
---@field public abs fun(self: self): self
---@field public clamp fun(self: self, lower: self, upper: self): self
---@field public iclampLength fun(self: self, clamp: number)
---@field public clampLength fun(self: self, clamp: number): self
---@field public icross fun(self: self, b: self, out: self)
---@field public cross fun(self: self, b: self): self
---@field public distance fun(self: self, b: self): number
---@field public distanceSquared fun(self: self, b: self): number
---@field public dot fun(self: self, b: self): number
---@field public approximatelyEqual fun(self: self, b: self): boolean
---@field public equal fun(self: self, b: self): boolean
---@field public iinverse fun(self: self)
---@field public inverse fun(self: self): self
---@field public isZero fun(self: self): boolean
---@field public length fun(self: self): number
---@field public lengthSquared fun(self: self): number
---@field public ilerp fun(self: self, b: self, t: number)
---@field public lerp fun(self: self, b: self, t: number): self
---@field public lerpv fun(self: self, b: self, tv: self): self
---@field public max fun(self: self, b: self): self
---@field public maxComponent fun(self: self): number
---@field public min fun(self: self, b: self): self
---@field public minComponent fun(self: self): number
---@field public inormalize fun(self: self)
---@field public normalize fun(self: self): self
---@field public pNormalize fun(self: self, p: number): self
---@field public project fun(self: self, b: self): self
---@field public reject fun(self: self, b: self): self
---@field public iscale fun(self: self, s: number)
---@field public scale fun(self: self, s: number): self
---@field public set fun(self: self, x: number, y: number, z: number)
---@field public setv fun(self: self, other: self)
---@field public sqrt fun(self: self): self

---@class Vec3f : Vec3Base
---@operator add(Vec3f|number): Vec3f
---@operator sub(Vec3f|number): Vec3f
---@operator mul(Vec3f|number): Vec3f
---@operator div(Vec3f|number): Vec3f
---@operator pow(Vec3f): Vec3f
---@operator unm: Vec3f
---@overload fun(x?: number, y?: number, z?: number): Vec3f
Vec3f = {}
---@return Vec3f
function Vec3f.Identity() end

---@class Vec3d : Vec3Base
---@field public toVec3i fun(self: Vec3d): Vec3i
---@field public toVec3f fun(self: Vec3d): Vec3f
---@field public toVec2d fun(self: Vec3d): Vec2d
---@field public toVec4d fun(self: Vec3d): Vec4d
---@operator add(Vec3d|number): Vec3d
---@operator sub(Vec3d|number): Vec3d
---@operator mul(Vec3d|number): Vec3d
---@operator div(Vec3d|number): Vec3d
---@operator pow(Vec3d): Vec3d
---@operator unm: Vec3d
---@overload fun(x?: number, y?: number, z?: number): Vec3d
Vec3d = {}
---@return Vec3d
function Vec3d.Identity() end

---@class Vec3i : Vec3Base
---@field public toVec3f fun(self: Vec3i): Vec3f
---@field public toVec3d fun(self: Vec3i): Vec3d
---@field public toVec2i fun(self: Vec3i): Vec2i
---@field public toVec4i fun(self: Vec3i): Vec4i
---@operator add(Vec3i|number): Vec3i
---@operator sub(Vec3i|number): Vec3i
---@operator mul(Vec3i|number): Vec3i
---@operator div(Vec3i|number): Vec3i
---@operator pow(Vec3i): Vec3i
---@operator unm: Vec3i
---@overload fun(x?: integer, y?: integer, z?: integer): Vec3i
Vec3i = {}
---@return Vec3i
function Vec3i.Identity() end

---@class Vec3u : Vec3Base
---@overload fun(x?: integer, y?: integer, z?: integer): Vec3u
Vec3u = {}

---@class Position : Vec3Base
---@field public toVec3i fun(self: Position): Vec3i
---@field public toVec3f fun(self: Position): Vec3f
---@field public toVec3d fun(self: Position): Vec3d
---@field public relativeTo fun(self: Position, frame: Position|Vec3Base): Vec3f
---@operator add(Position|Vec3Base|number): Position
---@operator sub(Position|Vec3Base|number): Position
---@operator mul(Position|Vec3Base|number): Position
---@operator div(Position|Vec3Base|number): Position
---@operator pow(Position): Position
---@operator unm: Position
---@overload fun(x?: number, y?: number, z?: number): Position
Position = {}
---@return Position
function Position.Identity() end

--------------------------------------------------------------------------------
-- Vec4 types (Vec4f, Vec4d, Vec4i, Vec4u)

---@class Vec4Base
---@field public x number
---@field public y number
---@field public z number
---@field public w number
---@field public clone fun(self: self): self
---@field public iadd fun(self: self, b: self)
---@field public idiv fun(self: self, b: self)
---@field public idivs fun(self: self, s: number)
---@field public divs fun(self: self, s: number): self
---@field public imadds fun(self: self, b: self, s: number)
---@field public imul fun(self: self, b: self)
---@field public imuls fun(self: self, s: number)
---@field public muls fun(self: self, s: number): self
---@field public isub fun(self: self, b: self)
---@field public abs fun(self: self): self
---@field public clamp fun(self: self, lower: self, upper: self): self
---@field public iclampLength fun(self: self, clamp: number)
---@field public clampLength fun(self: self, clamp: number): self
---@field public dot fun(self: self, b: self): number
---@field public approximatelyEqual fun(self: self, b: self): boolean
---@field public equal fun(self: self, b: self): boolean
---@field public isZero fun(self: self): boolean
---@field public length fun(self: self): number
---@field public lengthSquared fun(self: self): number
---@field public ilerp fun(self: self, b: self, t: number)
---@field public lerp fun(self: self, b: self, t: number): self
---@field public normalize fun(self: self): self
---@field public toVec4i fun(self: self): Vec4i
---@field public toVec4f fun(self: self): Vec4f
---@field public toVec4d fun(self: self): Vec4d
---@field public toVec2i fun(self: self): Vec2i
---@field public toVec2f fun(self: self): Vec2f
---@field public toVec2d fun(self: self): Vec2d
---@field public toVec3i fun(self: self): Vec3i
---@field public toVec3f fun(self: self): Vec3f
---@field public toVec3d fun(self: self): Vec3d

---@class Vec4f : Vec4Base
---@operator add(Vec4f|number): Vec4f
---@operator sub(Vec4f|number): Vec4f
---@operator mul(Vec4f|number): Vec4f
---@operator div(Vec4f|number): Vec4f
---@operator pow(Vec4f): Vec4f
---@operator unm: Vec4f
---@overload fun(x?: number, y?: number, z?: number, w?: number): Vec4f
Vec4f = {}
---@return Vec4f
function Vec4f.Identity() end

---@class Vec4d : Vec4Base
---@operator add(Vec4d|number): Vec4d
---@operator sub(Vec4d|number): Vec4d
---@operator mul(Vec4d|number): Vec4d
---@operator div(Vec4d|number): Vec4d
---@operator pow(Vec4d): Vec4d
---@operator unm: Vec4d
---@overload fun(x?: number, y?: number, z?: number, w?: number): Vec4d
Vec4d = {}
---@return Vec4d
function Vec4d.Identity() end

---@class Vec4i : Vec4Base
---@operator add(Vec4i|number): Vec4i
---@operator sub(Vec4i|number): Vec4i
---@operator mul(Vec4i|number): Vec4i
---@operator div(Vec4i|number): Vec4i
---@operator pow(Vec4i): Vec4i
---@operator unm: Vec4i
---@overload fun(x?: integer, y?: integer, z?: integer, w?: integer): Vec4i
Vec4i = {}
---@return Vec4i
function Vec4i.Identity() end

---@class Vec4u : Vec4Base
---@overload fun(x?: integer, y?: integer, z?: integer, w?: integer): Vec4u
Vec4u = {}

--------------------------------------------------------------------------------
-- Color, Box3, and Quat ffi_ext extensions

---@class Color
---@field public r number
---@field public g number
---@field public b number
---@field public a number
---@field public clone fun(self: Color): Color
---@field public desaturate fun(self: Color, amount: number)
---@field public lerp fun(self: Color, target: Color, t: number): Color
---@field public lum fun(self: Color): number
---@field public toVec3 fun(self: Color): Vec3f
---@overload fun(r?: number, g?: number, b?: number, a?: number): Color
Color = {}
---@param h number
---@param s number
---@param l number
---@return Color
function Color.FromHSL(h, s, l) end
---@param K number
---@param gamma? number
---@return Color
function Color.FromTemperature(K, gamma) end
---@param rng RNG
---@param minHue number
---@param maxHue number
---@param minSat number
---@param maxSat number
---@param minLum number
---@param maxLum number
---@return Color
function Color.Random(rng, minHue, maxHue, minSat, maxSat, minLum, maxLum) end

---@class Box3Base
---@field public lowerx number
---@field public lowery number
---@field public lowerz number
---@field public upperx number
---@field public uppery number
---@field public upperz number
---@field public clone fun(self: self): self

---@class Box3f : Box3Base
---@overload fun(lowerx?: number, lowery?: number, lowerz?: number, upperx?: number, uppery?: number, upperz?: number): Box3f
Box3f = {}

---@class Box3d : Box3Base
---@overload fun(lowerx?: number, lowery?: number, lowerz?: number, upperx?: number, uppery?: number, upperz?: number): Box3d
Box3d = {}

---@class Box3i : Box3Base
---@overload fun(lowerx?: integer, lowery?: integer, lowerz?: integer, upperx?: integer, uppery?: integer, upperz?: integer): Box3i
Box3i = {}

---@class Quat
---@field public x number
---@field public y number
---@field public z number
---@field public w number
---@field public getAxisX fun(self: Quat): Vec3f
---@field public getAxisY fun(self: Quat): Vec3f
---@field public getAxisZ fun(self: Quat): Vec3f
---@field public getRight fun(self: Quat): Vec3f
---@field public getUp fun(self: Quat): Vec3f
---@field public getForward fun(self: Quat): Vec3f
---@field public mulV fun(self: Quat, v: Vec3f): Vec3f
---@operator mul(Quat): Quat
Quat = {}

---@class Matrix
---@field public mulBox fun(self: Matrix, box: Box3f): Box3f
---@field public mulDir fun(self: Matrix, dir: Vec3f): Vec3f
---@field public mulPoint fun(self: Matrix, p: Vec3f): Vec3f
---@field public mulVec fun(self: Matrix, v: Vec4f): Vec4f
---@field public getRight fun(self: Matrix): Vec3f
---@field public getUp fun(self: Matrix): Vec3f
---@field public getForward fun(self: Matrix): Vec3f
---@field public getPos fun(self: Matrix): Vec3f
---@field public getRow fun(self: Matrix): Vec4f
---@operator add(Matrix): Matrix
---@operator mul(Matrix): Matrix

---@class RNG
---@field public choose fun(self: RNG, t: table): any
---@field public getAxis2 fun(self: RNG): Vec2f
---@field public getAxis3 fun(self: RNG): Vec3f
---@field public getDir2 fun(self: RNG): Vec2f
---@field public getDir3 fun(self: RNG): Vec3f
---@field public getDisc fun(self: RNG): Vec2f
---@field public getSphere fun(self: RNG): Vec3f
---@field public getVec2 fun(self: RNG, l: number, u: number): Vec2f
---@field public getVec3 fun(self: RNG, l: number, u: number): Vec3f
---@field public getVec4 fun(self: RNG, l: number, u: number): Vec4f
---@field public getQuat fun(self: RNG): Quat
