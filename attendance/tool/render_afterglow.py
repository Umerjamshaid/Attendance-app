"""Render the embedded Afterglow shader to the mobile loop and its still.

From attendance/: python tool/render_afterglow.py
Requires wgpu, imageio-ffmpeg and Pillow in the tool environment.
"""

import math
from pathlib import Path
import struct
import subprocess

from imageio_ffmpeg import get_ffmpeg_exe
from PIL import Image
import wgpu


ART = Path(__file__).resolve().parents[1] / "assets" / "rive"
WIDTH, HEIGHT, FPS, SECONDS = 960, 2080, 60, 8


def main():
    # The exported Rive file retains the WGSL source next to its GPU bytecode.
    asset = (ART / "afterglow.riv").read_bytes()
    start = asset.index(b"struct Settings {\n")
    end = asset.index(b"return vec4<f32>((_e101 + vec3(_e102)), 1f);", start)
    shader = asset[start : asset.index(b"\n}", end) + 2].decode("ascii")

    device = wgpu.gpu.request_adapter_sync().request_device_sync()
    texture = device.create_texture(
        size=(WIDTH, HEIGHT, 1),
        format="rgba8unorm",
        usage=wgpu.TextureUsage.RENDER_ATTACHMENT | wgpu.TextureUsage.COPY_SRC,
    )
    view = texture.create_view()
    module = device.create_shader_module(code=shader)
    pipeline = device.create_render_pipeline(
        layout="auto",
        vertex={"module": module, "entry_point": "vs"},
        fragment={
            "module": module,
            "entry_point": "fs",
            "targets": [{"format": texture.format}],
        },
    )
    settings = device.create_buffer(
        size=16, usage=wgpu.BufferUsage.UNIFORM | wgpu.BufferUsage.COPY_DST
    )
    bind_group = device.create_bind_group(
        layout=pipeline.get_bind_group_layout(0),
        entries=[{"binding": 0, "resource": {"buffer": settings}}],
    )
    output = ART / "afterglow-loop.mp4"
    with subprocess.Popen(
        [
            get_ffmpeg_exe(), "-hide_banner", "-loglevel", "error", "-y",
            "-f", "rawvideo", "-pixel_format", "rgba", "-video_size",
            f"{WIDTH}x{HEIGHT}", "-framerate", str(FPS), "-i", "-",
            "-an", "-vf", "scale=out_color_matrix=bt709", "-c:v", "libx264",
            "-pix_fmt", "yuv420p", "-profile:v", "high", "-level:v", "4.2",
            "-preset", "fast", "-crf", "17", "-colorspace", "bt709",
            "-color_primaries", "bt709", "-color_trc", "bt709",
            "-movflags", "+faststart", str(output),
        ],
        stdin=subprocess.PIPE,
    ) as encoder:
        frames = FPS * SECONDS
        for frame in range(frames):
            # Look 2 is the authored fabric treatment. The phase is periodic.
            device.queue.write_buffer(
                settings, 0, struct.pack("<4f", math.tau * frame / frames, 2, 0, 0)
            )
            commands = device.create_command_encoder()
            paint = commands.begin_render_pass(
                color_attachments=[
                    {
                        "view": view,
                        "clear_value": (0, 0, 0, 1),
                        "load_op": "clear",
                        "store_op": "store",
                    }
                ]
            )
            paint.set_pipeline(pipeline)
            paint.set_bind_group(0, bind_group)
            paint.draw(3)
            paint.end()
            device.queue.submit([commands.finish()])
            pixels = device.queue.read_texture(
                {"texture": texture},
                {"bytes_per_row": WIDTH * 4, "rows_per_image": HEIGHT},
                (WIDTH, HEIGHT, 1),
            )
            if frame == 0:
                Image.frombytes("RGBA", (WIDTH, HEIGHT), bytes(pixels)).convert(
                    "RGB"
                ).save(ART / "afterglow-still.webp", quality=92)
            encoder.stdin.write(pixels)
        encoder.stdin.close()
        if encoder.wait():
            raise RuntimeError("FFmpeg failed to encode Afterglow")


if __name__ == "__main__":
    main()
