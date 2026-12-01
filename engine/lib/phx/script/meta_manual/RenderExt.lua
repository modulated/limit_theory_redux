-- Manual LuaLS type definitions for Render API v2 ffi_ext wrappers.
-- These ffi_ext files inject the global `Renderer` singleton so Lua call sites
-- don't pass it explicitly. Kept in meta_manual/ so luajit_ffi_gen never overwrites them.

---@meta

---@class TexDesc
---@field mips? boolean|integer
---@field usage? integer

---@class TexViewOpts
---@field baseMip? integer
---@field mipCount? integer

--------------------------------------------------------------------------------
-- RenderPass (ffi_ext/RenderPass.lua)

---@class RenderPass
---@field public finish fun(self: RenderPass)
---@field public setPipeline fun(self: RenderPass, pipeline: Pipeline|integer)
---@field public setInputs fun(self: RenderPass, ...: TexView|Sampler|integer)
---@field public setInput fun(self: RenderPass, slot: integer, view: TexView, sampler: Sampler|integer)
---@field public clearInput fun(self: RenderPass, slot: integer)
---@field public setBindGroup fun(self: RenderPass, group: integer, bindGroup: BindGroup)
---@field public drawMesh fun(self: RenderPass, mesh: Mesh)
---@field public drawMeshInstanced fun(self: RenderPass, mesh: Mesh, instances: ffi.cdata*, count: integer)
---@field public drawInstancedIndices fun(self: RenderPass, mesh: Mesh, indices: ffi.cdata*, count: integer)
---@field public drawFullscreen fun(self: RenderPass)
---@field public setViewport fun(self: RenderPass, x: number, y: number, width: number, height: number)
---@field public setScissor fun(self: RenderPass, x: number, y: number, width: number, height: number)
---@field public clearScissor fun(self: RenderPass)
---@field public setUiTransform fun(self: RenderPass, transform: Matrix)
---@field public alloc fun(self: RenderPass, T: ffi.ctype*): any

--------------------------------------------------------------------------------
-- Shader (ffi_ext/Shader.lua)

---@class Shader
---@field public Create fun(vs: string, fs: string): Shader
---@field public Load fun(vsName: string, fsName: string): Shader
---@field public blockType fun(self: Shader, name: string): ffi.ctype*
---@field public reload fun(self: Shader): boolean

--------------------------------------------------------------------------------
-- Pipeline & Sampler (ffi_ext/Pipeline.lua, ffi_ext/Sampler.lua)

---@class Pipeline
---@field public Get fun(desc: PipelineDesc): integer

---@class Sampler
---@field public Get fun(desc: SamplerDesc): integer

--------------------------------------------------------------------------------
-- Tex1D / Tex2D / Tex3D / TexCube (ffi_ext/Tex*.lua)

---@class Tex1D
---@field public Create fun(size: integer, format: TexFormat, desc?: TexDesc): Tex1D
---@field public view fun(self: Tex1D, opts?: TexViewOpts): TexView
---@field public genMipmap fun(self: Tex1D)
---@field public getDataBytes fun(self: Tex1D, pf: PixelFormat, df: DataFormat): Bytes
---@field public setDataBytes fun(self: Tex1D, data: Bytes|ffi.cdata*, pf: PixelFormat, df: DataFormat)
---@field public setTexel fun(self: Tex1D, x: integer, r: number, g: number, b: number, a: number)

---@class Tex2D
---@field public Create fun(sx: integer, sy: integer, format: TexFormat, desc?: TexDesc): Tex2D
---@field public Load fun(name: string): Tex2D
---@field public ScreenCapture fun(): Tex2D
---@field public view fun(self: Tex2D, opts?: TexViewOpts): TexView
---@field public save fun(self: Tex2D, path: string)
---@field public clear fun(self: Tex2D, r: number, g: number, b: number, a: number)
---@field public deepClone fun(self: Tex2D): Tex2D
---@field public genMipmap fun(self: Tex2D)
---@field public getDataBytes fun(self: Tex2D, pf: PixelFormat, df: DataFormat): Bytes
---@field public setDataBytes fun(self: Tex2D, data: Bytes|ffi.cdata*, pf: PixelFormat, df: DataFormat)
---@field public setTexel fun(self: Tex2D, x: integer, y: integer, r: number, g: number, b: number, a: number)

---@class Tex3D
---@field public Create fun(sx: integer, sy: integer, sz: integer, format: TexFormat, desc?: TexDesc): Tex3D
---@field public view fun(self: Tex3D, opts?: TexViewOpts): TexView
---@field public genMipmap fun(self: Tex3D)
---@field public getDataBytes fun(self: Tex3D, pf: PixelFormat, df: DataFormat): Bytes
---@field public setDataBytes fun(self: Tex3D, data: Bytes|ffi.cdata*, pf: PixelFormat, df: DataFormat)

---@class TexCube
---@field public Create fun(size: integer, format: TexFormat, desc?: TexDesc): TexCube
---@field public Load fun(path: string): TexCube
---@field public view fun(self: TexCube, opts?: TexViewOpts): TexView
---@field public clear fun(self: TexCube, r: number, g: number, b: number, a: number)
---@field public save fun(self: TexCube, path: string)
---@field public saveLevel fun(self: TexCube, path: string, level: integer)
---@field public getDataBytes fun(self: TexCube, face: CubeFace, level: integer, pf: PixelFormat, df: DataFormat): Bytes
---@field public genMipmap fun(self: TexCube)
---@field public setDataBytes fun(self: TexCube, data: Bytes|ffi.cdata*, face: CubeFace, level: integer, pf: PixelFormat, df: DataFormat)
---@field public genIRMap fun(self: TexCube, sampleCount: integer): TexCube

--------------------------------------------------------------------------------
-- Mesh & Font (ffi_ext/Mesh.lua, ffi_ext/Font.lua)

---@class Mesh
---@field public getBound fun(self: Mesh): Box3f
---@field public getCenter fun(self: Mesh): Vec3f
---@field public computeAO fun(self: Mesh, radius: number)
---@field public computeOcclusion fun(self: Mesh, tex: Tex3D, radius: number)
---@field public resourceId fun(self: Mesh): integer
---@field public drawNormals fun(self: Mesh, scale: number)

---@class Font
---@field public Load fun(name: string, size: integer): Font
---@field public getSize fun(self: Font, text: string): Vec4i
---@field public getSize2 fun(self: Font, text: string): Vec2i
---@field public draw fun(self: Font, text: string, x: number, y: number, color: Color)
---@field public drawOutlined fun(self: Font, text: string, x: number, y: number, color: Color, outlineColor: Color)

--------------------------------------------------------------------------------
-- Imm (ffi_ext/Imm.lua)

---@class Imm
---@field public Rect fun(x: number, y: number, w: number, h: number, color: Color)
---@field public Border fun(s: number, x: number, y: number, w: number, h: number, color: Color)
---@field public Image fun(tex: Tex2D|TexView, sampler: Sampler|integer, x: number, y: number, w: number, h: number, u0: number, v0: number, u1: number, v1: number, color: Color)
---@field public Icon fun(tex: Tex2D|TexView, sampler: Sampler|integer, x: number, y: number, w: number, h: number, color: Color)
---@field public Shape fun(shape: Shape|integer, x: number, y: number, w: number, h: number, color: Color, a?: number, b?: number, c?: number, d?: number)
---@field public Tri fun(x1: number, y1: number, x2: number, y2: number, x3: number, y3: number, color: Color)
---@field public TriGlow fun(x1: number, y1: number, x2: number, y2: number, x3: number, y3: number, color: Color, pad: number)
---@field public Line fun(x1: number, y1: number, x2: number, y2: number, color: Color, width: number)
---@field public LineGlow fun(x1: number, y1: number, x2: number, y2: number, color: Color, fade: boolean, pad: number)
---@field public Point fun(x: number, y: number, size: number, color: Color)
---@field public Box3 fun(b: Box3f|Box3d)
---@field public Line3 fun(p1: Vec3f|Position, p2: Vec3f|Position, color: Color, width: number, depth?: boolean)
---@field public Point3 fun(p: Vec3f|Position, color: Color, size: number, depth?: boolean)
