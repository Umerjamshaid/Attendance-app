type Glow = {
    canvas: GPUCanvas?,
    pipeline: GPUPipeline?,
    uniforms: GPUBuffer?,
    group: GPUBindGroup?,
    phase: number,
    data: buffer,
}

local function init(self: Glow, context: Context): boolean
    local shader = context:shader("glow")
    assert(shader)
    local canvas = context:gpuCanvas({width = 864, height = 1840})
    local pipeline = GPUPipeline.new({
        vertex = {module = shader, entryPoint = 'vs'},
        fragment = {module = shader, entryPoint = 'fs'},
        vertexLayout = {},
        colorTargets = {{format = canvas.format}},
    })
    local uniforms = GPUBuffer.new({size = 16, usage = 'uniform'})
    self.group = GPUBindGroup.new({
        layout = pipeline:getBindGroupLayout(0),
        ubos = {{slot = 0, buffer = uniforms}},
    })
    self.canvas, self.pipeline, self.uniforms = canvas, pipeline, uniforms
    return true
end

local function advance(self: Glow, seconds: number): boolean
    self.phase = (self.phase + seconds * math.pi / 3) % (2 * math.pi)
    return true
end

local function draw(self: Glow, renderer: Renderer)
    local canvas, pipeline, uniforms, group = self.canvas, self.pipeline, self.uniforms, self.group
    if not canvas or not pipeline or not uniforms or not group then return end
    buffer.writef32(self.data, 0, self.phase)
    uniforms:write(self.data)
    local pass = canvas:beginRenderPass({
        color = {{loadOp = 'clear', storeOp = 'store', clearColor = {0, 0, 0, 1}}},
    })
    pass:setPipeline(pipeline)
    pass:setBindGroup(0, group)
    pass:draw(3)
    pass:finish()
    renderer:save()
    renderer:transform(Mat2D.withScale(Vector.xy(0.5, 0.5)))
    renderer:drawImage(canvas.image, ImageSampler('clamp', 'clamp', 'bilinear'), 'srcOver', 1)
    renderer:restore()
end

return function(): Layout<Glow>
    return {
        canvas = nil, pipeline = nil, uniforms = nil, group = nil,
        phase = 0, data = buffer.create(16), init = init, advance = advance, draw = draw,
    }
end
