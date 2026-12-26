#!/usr/bin/env /usr/bin/python3
"""
Processes real CC0 ambientCG photogrammetry PBR packs into web-optimized maps with
realistic rain-wet puddle masks (albedo darkening, roughness=0.05, flattened normals),
plus generates crisp alpha decals, muzzle flash, smoke puff, stencils, and lens dirt.
"""
import glob
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter

SRC = "/home/antigravity/assets_src/ambientcg"
OUT = "/home/antigravity/darshi-hub/mw4/godot_project/assets/textures"
os.makedirs(OUT, exist_ok=True)


def find_map(folder, suffix):
    hits = sorted(glob.glob(os.path.join(folder, f"*_{suffix}.jpg")))
    if not hits:
        hits = sorted(glob.glob(os.path.join(folder, f"*_{suffix}.png")))
    return hits[0] if hits else None


def periodic_fbm(size, octaves=4, seed=11):
    rng = np.random.default_rng(seed)
    acc = np.zeros((size, size), dtype=np.float32)
    amp = 0.5
    norm = 0.0
    for o in range(octaves):
        freq = 2 ** (o + 1)
        grid = rng.random((freq, freq)).astype(np.float32)
        im = Image.fromarray((grid * 255).astype(np.uint8)).resize((size, size), Image.BICUBIC)
        acc += (np.asarray(im, dtype=np.float32) / 255.0) * amp
        norm += amp
        amp *= 0.5
    return acc / norm


def process_material(name, size=512, wet_puddles=False, puddle_seed=11, tint=None, rough_bias=0.0):
    folder = os.path.join(SRC, name)
    c_path = find_map(folder, "Color")
    n_path = find_map(folder, "NormalGL") or find_map(folder, "NormalDX")
    r_path = find_map(folder, "Roughness")
    m_path = find_map(folder, "Metalness")
    ao_path = find_map(folder, "AmbientOcclusion")

    if not c_path:
        print(f"SKIP {name} (no Color map)")
        return

    c = np.asarray(Image.open(c_path).convert("RGB").resize((size, size), Image.LANCZOS), dtype=np.float32) / 255.0
    if tint is not None:
        c = np.clip(c * np.asarray(tint, dtype=np.float32), 0.0, 1.0)
    if ao_path:
        ao = np.asarray(Image.open(ao_path).convert("L").resize((size, size), Image.LANCZOS), dtype=np.float32) / 255.0
        # Bake subtle contact AO into albedo for Compatibility renderer richness
        c = np.clip(c * (0.68 + 0.32 * ao[..., None]), 0.0, 1.0)

    if r_path:
        r = np.asarray(Image.open(r_path).convert("L").resize((size, size), Image.LANCZOS), dtype=np.float32) / 255.0
    else:
        r = np.full((size, size), 0.72, dtype=np.float32)
    r = np.clip(r + rough_bias, 0.04, 0.98)

    if n_path:
        n = np.asarray(Image.open(n_path).convert("RGB").resize((size, size), Image.LANCZOS), dtype=np.float32) / 255.0
    else:
        n = np.dstack([np.full((size, size), 0.5), np.full((size, size), 0.5), np.ones((size, size))]).astype(np.float32)

    if wet_puddles:
        noise = periodic_fbm(size, octaves=4, seed=puddle_seed)
        # Smooth puddle mask: standing rainwater pools + damp halo around them
        damp = np.clip((noise - 0.36) / 0.20, 0.0, 1.0)
        puddle = np.clip((noise - 0.53) / 0.09, 0.0, 1.0)
        puddle = puddle * puddle * (3 - 2 * puddle)  # smoothstep
        # Darken wet porous concrete/asphalt sharply
        c = c * (1.0 - 0.38 * damp[..., None] - 0.16 * puddle[..., None])
        # Mirror-like rainwater puddles vs damp concrete
        r = r * (1.0 - 0.38 * damp) * (1.0 - puddle) + 0.045 * puddle
        # Flatten normal inside standing water (plus ultra-subtle rain ripple hint)
        flat = np.array([0.5, 0.5, 1.0], dtype=np.float32)
        n = n * (1.0 - 0.88 * puddle[..., None]) + flat * (0.88 * puddle[..., None])

    Image.fromarray((np.clip(c, 0, 1) * 255).astype(np.uint8)).save(os.path.join(OUT, f"{name}_color.jpg"), quality=84, optimize=True)
    Image.fromarray((np.clip(r, 0, 1) * 255).astype(np.uint8)).save(os.path.join(OUT, f"{name}_rough.jpg"), quality=82, optimize=True)
    Image.fromarray((np.clip(n, 0, 1) * 255).astype(np.uint8)).save(os.path.join(OUT, f"{name}_normal.jpg"), quality=84, optimize=True)
    if m_path:
        m = Image.open(m_path).convert("L").resize((size, size), Image.LANCZOS)
        m.save(os.path.join(OUT, f"{name}_metal.jpg"), quality=80, optimize=True)
    print(f"Processed PBR {name} ({size}x{size}, wet={wet_puddles})")


def make_decals_and_vfx():
    rng = np.random.default_rng(123)

    # 1. Bullet hole concrete (128x128 RGBA)
    sz = 128
    y, x = np.mgrid[0:sz, 0:sz] - sz / 2
    dist = np.sqrt(x * x + y * y) / (sz / 2)
    ang = np.arctan2(y, x)
    jitter = 0.08 * np.sin(ang * 7 + 1.2) + 0.06 * np.sin(ang * 13 + 0.5)
    core = np.clip(1.0 - (dist + jitter) / 0.24, 0, 1)
    chip = np.clip(1.0 - (dist + jitter * 1.4) / 0.54, 0, 1)
    dust = np.clip(1.0 - dist / 0.90, 0, 1) * 0.45
    noise = periodic_fbm(sz, octaves=3, seed=4)
    col = np.zeros((sz, sz, 4), dtype=np.float32)
    # Pale chipped concrete ring, pitch black entry center
    col[..., 0] = 0.62 * chip * (1 - core) + 0.06 * core + 0.52 * dust * (1 - chip)
    col[..., 1] = 0.60 * chip * (1 - core) + 0.06 * core + 0.50 * dust * (1 - chip)
    col[..., 2] = 0.56 * chip * (1 - core) + 0.05 * core + 0.46 * dust * (1 - chip)
    col[..., 3] = np.clip(core * 1.0 + chip * (0.72 + 0.28 * noise) + dust * noise, 0, 1)
    Image.fromarray((col * 255).astype(np.uint8)).save(os.path.join(OUT, "bullet_concrete.png"))

    # 2. Blood splatter decal (128x128 RGBA)
    col = np.zeros((sz, sz, 4), dtype=np.float32)
    n2 = periodic_fbm(sz, octaves=4, seed=29)
    mask = np.clip((1.0 - dist * 1.15) * 1.35 + (n2 - 0.5) * 1.2, 0, 1)
    alpha = np.clip((mask - 0.36) * 3.8, 0, 1)
    col[..., 0] = 0.34 + 0.14 * (1 - dist)
    col[..., 1] = 0.025
    col[..., 2] = 0.02
    col[..., 3] = alpha * 0.88
    Image.fromarray((np.clip(col, 0, 1) * 255).astype(np.uint8)).save(os.path.join(OUT, "blood_splatter.png"))

    # 3. Flashbang scorch mark (256x256 RGBA)
    s2 = 256
    y2, x2 = np.mgrid[0:s2, 0:s2] - s2 / 2
    d2 = np.sqrt(x2 * x2 + y2 * y2) / (s2 / 2)
    n3 = periodic_fbm(s2, octaves=4, seed=77)
    alpha = np.clip((1.0 - d2) * 1.25 - (1 - n3) * 0.35, 0, 1) ** 1.3
    sc = np.zeros((s2, s2, 4), dtype=np.float32)
    sc[..., 0] = 0.07
    sc[..., 1] = 0.065
    sc[..., 2] = 0.06
    sc[..., 3] = alpha * 0.86
    Image.fromarray((sc * 255).astype(np.uint8)).save(os.path.join(OUT, "scorch_mark.png"))

    # 4. Photorealistic muzzle flash starburst (256x256 RGBA)
    ang2 = np.arctan2(y2, x2)
    spikes = np.abs(np.cos(ang2 * 4 + 0.3)) ** 3.5 + 0.7 * np.abs(np.cos(ang2 * 6 - 0.8)) ** 4.0
    spikes = np.clip(spikes, 0, 1.3)
    core_g = np.exp(-(d2 * 4.2) ** 2)
    flare = np.exp(-(d2 * 2.1) ** 1.7) * spikes * 0.9
    halo = np.exp(-(d2 * 1.6) ** 2) * 0.45
    val = np.clip(core_g * 1.3 + flare + halo, 0, 1.5)
    mf = np.zeros((s2, s2, 4), dtype=np.float32)
    mf[..., 0] = np.clip(val * 1.4, 0, 1)
    mf[..., 1] = np.clip(val * 0.85 + core_g * 0.5, 0, 1)
    mf[..., 2] = np.clip(core_g * 0.9 + val * 0.18, 0, 1)
    mf[..., 3] = np.clip(val * 1.1, 0, 1)
    Image.fromarray((mf * 255).astype(np.uint8)).save(os.path.join(OUT, "muzzle_flash.png"))

    # 5. Soft smoke puff sprite (128x128 RGBA)
    sm = np.zeros((sz, sz, 4), dtype=np.float32)
    sn = periodic_fbm(sz, octaves=4, seed=91)
    a_sm = np.clip((1.0 - dist * 1.05), 0, 1) ** 1.7 * (0.45 + 0.75 * sn)
    sm[..., 0] = 0.72
    sm[..., 1] = 0.73
    sm[..., 2] = 0.74
    sm[..., 3] = np.clip(a_sm, 0, 1)
    Image.fromarray((sm * 255).astype(np.uint8)).save(os.path.join(OUT, "smoke_puff.png"))

    # 6. Bodycam Lens Dirt / Micro-Droplets / Edge Smudges (512x512 grayscale)
    lsz = 512
    dirt = np.zeros((lsz, lsz), dtype=np.float32)
    img_d = Image.new("L", (lsz, lsz), 0)
    dr = ImageDraw.Draw(img_d)
    # Tiny rain droplets clustered near rim
    for _ in range(55):
        cx = int(rng.uniform(0, lsz))
        cy = int(rng.uniform(0, lsz))
        # bias toward edges
        if abs(cx - lsz / 2) < 120 and abs(cy - lsz / 2) < 110:
            if rng.random() < 0.72:
                continue
        rr = int(rng.uniform(2, 9))
        val = int(rng.uniform(55, 165))
        dr.ellipse((cx - rr, cy - rr, cx + rr, cy + rr), fill=val)
    # Fine optical scratches
    for _ in range(18):
        x0 = rng.uniform(0, lsz)
        y0 = rng.uniform(0, lsz)
        a = rng.uniform(0, np.pi)
        ln = rng.uniform(20, 95)
        dr.line((x0, y0, x0 + np.cos(a) * ln, y0 + np.sin(a) * ln), fill=int(rng.uniform(25, 70)), width=1)
    img_d = img_d.filter(ImageFilter.GaussianBlur(radius=1.8))
    arr_d = np.asarray(img_d, dtype=np.float32) / 255.0
    smudge = periodic_fbm(lsz, octaves=3, seed=66) ** 2.4 * 0.42
    dirt = np.clip(arr_d + smudge, 0, 1)
    Image.fromarray((dirt * 255).astype(np.uint8)).save(os.path.join(OUT, "lens_dirt.png"))

    # 7. Weathered Caution Hazard Stripe (256x256)
    hz = Image.new("RGB", (256, 256), (172, 134, 24))
    dh = ImageDraw.Draw(hz)
    for i in range(-256, 512, 64):
        dh.polygon([(i, 0), (i + 32, 0), (i - 224, 256), (i - 256, 256)], fill=(28, 28, 26))
    arr_h = np.asarray(hz, dtype=np.float32) / 255.0
    grime = periodic_fbm(256, octaves=4, seed=55)
    arr_h = np.clip(arr_h * (0.55 + 0.55 * grime[..., None]), 0, 1)
    Image.fromarray((arr_h * 255).astype(np.uint8)).save(os.path.join(OUT, "hazard_stripe.jpg"), quality=84)

    # 8. Stencil wall decal ("SECTOR 04 // RESTRICTED")
    st = Image.new("RGBA", (512, 256), (0, 0, 0, 0))
    ds = ImageDraw.Draw(st)
    font_path = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
    if not os.path.exists(font_path):
        font_path = "/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf"
    try:
        f_lg = ImageFont.truetype(font_path, 76)
        f_sm = ImageFont.truetype(font_path, 34)
    except Exception:
        f_lg = f_sm = ImageFont.load_default()
    ds.rectangle((18, 20, 494, 236), outline=(218, 208, 186, 175), width=8)
    ds.text((40, 46), "SECTOR 04", fill=(224, 214, 192, 195), font=f_lg)
    ds.rectangle((40, 146, 472, 154), fill=(182, 54, 40, 195))
    ds.text((42, 168), "BREACH POINT  //  LIVE", fill=(215, 202, 180, 180), font=f_sm)
    # Weathering chips
    arr_s = np.asarray(st, dtype=np.float32) / 255.0
    wear = periodic_fbm(512, octaves=4, seed=18)[:256, :]
    arr_s[..., 3] *= np.clip((wear - 0.16) * 2.1, 0.0, 1.0)
    Image.fromarray((arr_s * 255).astype(np.uint8)).save(os.path.join(OUT, "stencil_sector04.png"))

    print("Generated decals, muzzle flash, smoke, lens dirt, hazard stripe, and stencil.")


if __name__ == "__main__":
    process_material("asphalt", size=512, wet_puddles=True, puddle_seed=11, tint=(0.76, 0.78, 0.82))
    process_material("concrete_floor", size=512, wet_puddles=True, puddle_seed=23, tint=(0.82, 0.83, 0.84))
    process_material("concrete_wall", size=512, wet_puddles=False, tint=(0.86, 0.86, 0.84), rough_bias=0.05)
    process_material("brick", size=512, wet_puddles=False, tint=(0.78, 0.74, 0.72), rough_bias=0.04)
    process_material("corrugated", size=512, wet_puddles=False, tint=(0.72, 0.76, 0.70), rough_bias=-0.05)
    process_material("rust_metal", size=512, wet_puddles=False, tint=(0.86, 0.82, 0.78), rough_bias=-0.04)
    process_material("wood_planks", size=512, wet_puddles=False, tint=(0.80, 0.76, 0.70))
    process_material("plaster", size=512, wet_puddles=False, tint=(0.84, 0.82, 0.78))
    process_material("metal_walkway", size=512, wet_puddles=False, tint=(0.78, 0.80, 0.82))
    process_material("gravel", size=512, wet_puddles=True, puddle_seed=37, tint=(0.78, 0.76, 0.72))
    make_decals_and_vfx()
