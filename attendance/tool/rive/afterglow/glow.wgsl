@group(0) @binding(0) var<uniform> clock: vec4<f32>;

struct Vertex {
    @builtin(position) position: vec4<f32>,
    @location(0) uv: vec2<f32>,
}

@vertex fn vs(@builtin(vertex_index) i: u32) -> Vertex {
    var triangle = array<vec2<f32>, 3>(vec2(-1., -1.), vec2(3., -1.), vec2(-1., 3.));
    let p = triangle[i];
    return Vertex(vec4(p, 0., 1.), p * vec2(.5, -.5) + .5);
}

fn noise(p: vec2<f32>) -> f32 {
    var v = fract(p.xyx * .1031);
    v += dot(v, v.yzx + 33.33);
    return fract((v.x + v.y) * v.z) - .5;
}

@fragment fn fs(f: Vertex) -> @location(0) vec4<f32> {
    let t = clock.x;
    let x = f.uv.x;
    let y = f.uv.y;
    let grain = noise(floor(f.position.xy));
    let base = vec3(.014, .016, .021);
    if (y > .64) { return vec4(base + grain * .013, 1.); }
    let bend = .062 * sin(x * 3.14) + .021 * sin(5.7*x + t) + .014 * cos(9.*x - t);
    let u = x + .79*y + .023 * sin(10.*y + t);
    let fibers = .048*sin(16.*u - t) + .027*sin(32.*u + t) + .012*sin(71.*u + 2.*t)
               + .009*sin(139.*u - t) + .004*sin(275.*u);
    let depth = y - bend + (fibers + grain*.066) * smoothstep(.06,.4,y);
    let silver = vec3(.948, .954, .969);
    let sky = vec3(.514, .769, 1.);
    let blue = vec3(.043, .373, .659);
    let charcoal = vec3(.09, .107, .14);
    var color = mix(silver, sky, smoothstep(-.04,.18,depth));
    color = mix(color, blue, smoothstep(.12,.27,depth));
    color = mix(color, charcoal, smoothstep(.225,.36,depth));
    color = mix(color, base, smoothstep(.31,.477,depth));
    let texture = .013 + .11 * smoothstep(.08,.31,y) * (1.-smoothstep(.41,.58,y));
    return vec4(color + grain * texture, 1.);
}
