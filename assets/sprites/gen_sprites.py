"""
Kuroko Jam sprite sheet generator — NBA Jam / 16-bit arcade pixel art style.
Produces two 384x64 RGBA PNGs, each with 8 frames of 48x64 pixels.
"""

from PIL import Image, ImageDraw

FRAME_W = 48
FRAME_H = 64
NUM_FRAMES = 8
SHEET_W = FRAME_W * NUM_FRAMES
SHEET_H = FRAME_H

TRANSPARENT = (0, 0, 0, 0)
OUTLINE = (0, 0, 0, 255)
SKIN = (198, 134, 66, 255)
SKIN_SHADOW = (160, 100, 44, 255)
WHITE = (255, 255, 255, 255)
HAIR = (20, 12, 5, 255)
SHORTS_WHITE = (230, 230, 230, 255)
SHOE_WHITE = (245, 245, 245, 255)
SHOE_BLACK = (25, 25, 25, 255)
SHOE_SOLE = (200, 200, 200, 255)
NUMBER_COLOR = (255, 255, 255, 255)
FIRE_ORANGE = (255, 140, 0, 220)
FIRE_YELLOW = (255, 220, 0, 180)
FIRE_RED = (220, 40, 0, 200)

# digit bitmaps 3x5 for jersey number "1" and "0"
DIGIT_1 = [
    [0,1,0],
    [1,1,0],
    [0,1,0],
    [0,1,0],
    [1,1,1],
]
DIGIT_0 = [
    [1,1,1],
    [1,0,1],
    [1,0,1],
    [1,0,1],
    [1,1,1],
]


def put(img, x, y, color):
    if 0 <= x < img.width and 0 <= y < img.height:
        img.putpixel((x, y), color)


def hline(img, x, y, w, color):
    for i in range(w):
        put(img, x + i, y, color)


def vline(img, x, y, h, color):
    for i in range(h):
        put(img, x, y + i, color)


def rect(img, x, y, w, h, color):
    for dy in range(h):
        for dx in range(w):
            put(img, x + dx, y + dy, color)


def outlined_rect(img, x, y, w, h, fill, outline=OUTLINE):
    rect(img, x, y, w, h, fill)
    hline(img, x, y, w, outline)
    hline(img, x, y + h - 1, w, outline)
    vline(img, x, y, h, outline)
    vline(img, x + w - 1, y, h, outline)


def draw_digit(img, digit_map, ox, oy, color):
    for row, bits in enumerate(digit_map):
        for col, bit in enumerate(bits):
            if bit:
                put(img, ox + col, oy + row, color)


def draw_number_10(img, ox, oy, color=NUMBER_COLOR):
    """Draw "10" centered around ox,oy in 3x5 pixel digits."""
    # "1" at col 0, gap 1 px, "0" starts at col 4
    draw_digit(img, DIGIT_1, ox, oy, color)
    draw_digit(img, DIGIT_0, ox + 4, oy, color)


def draw_head(img, cx, top_y, jersey_color):
    """Big head (10px wide, 10px tall) centered on cx."""
    w, h = 10, 10
    x = cx - w // 2
    y = top_y
    # skull
    outlined_rect(img, x, y, w, h, SKIN)
    # hair (top 3 rows, full width)
    rect(img, x + 1, y + 1, w - 2, 3, HAIR)
    # eyes row at y+5
    put(img, x + 2, y + 5, OUTLINE)
    put(img, x + 7, y + 5, OUTLINE)
    # mouth
    put(img, x + 3, y + 7, OUTLINE)
    put(img, x + 6, y + 7, OUTLINE)
    hline(img, x + 3, y + 8, 4, OUTLINE)
    # headband stripe (jersey color)
    hline(img, x + 1, y + 3, w - 2, jersey_color[:3] + (255,))


def draw_body_idle(img, cx, shoulder_y, jersey_color, shorts_color, shoe_color, jersey_num=True):
    """Torso + arms at idle (arms slightly out), shorts, legs, shoes."""
    # torso 10x12
    tx = cx - 5
    ty = shoulder_y
    outlined_rect(img, tx, ty, 10, 12, jersey_color)
    # jersey number
    if jersey_num:
        draw_number_10(img, tx + 1, ty + 4, NUMBER_COLOR)
    # left arm (to the left, hanging)
    outlined_rect(img, tx - 3, ty + 1, 3, 8, SKIN)
    # right arm (to the right, hanging)
    outlined_rect(img, tx + 10, ty + 1, 3, 8, SKIN)
    # shorts
    outlined_rect(img, tx, ty + 12, 10, 7, shorts_color)
    # legs
    outlined_rect(img, tx + 1, ty + 19, 3, 9, SKIN)
    outlined_rect(img, tx + 6, ty + 19, 3, 9, SKIN)
    # shoes
    # left shoe
    outlined_rect(img, tx, ty + 28, 5, 4, shoe_color)
    hline(img, tx, ty + 31, 5, SHOE_SOLE[:3] + (255,))
    # right shoe
    outlined_rect(img, tx + 5, ty + 28, 5, 4, shoe_color)
    hline(img, tx + 5, ty + 31, 5, SHOE_SOLE[:3] + (255,))


def draw_frame_idle(img, ox, jersey_color, shorts_color, shoe_color):
    cx = ox + 24
    head_top = 10
    draw_head(img, cx, head_top, jersey_color)
    draw_body_idle(img, cx, head_top + 10, jersey_color, shorts_color, shoe_color)


def draw_frame_run_a(img, ox, jersey_color, shorts_color, shoe_color):
    """Left foot forward, body leaning slightly."""
    cx = ox + 24
    head_top = 9
    draw_head(img, cx, head_top, jersey_color)
    tx = cx - 5
    ty = head_top + 10
    # torso slight lean (offset 1 right)
    outlined_rect(img, tx + 1, ty, 10, 11, jersey_color)
    draw_number_10(img, tx + 2, ty + 4, NUMBER_COLOR)
    # left arm back (raised behind)
    outlined_rect(img, tx - 2, ty, 3, 7, SKIN)
    # right arm forward
    outlined_rect(img, tx + 11, ty - 1, 3, 8, SKIN)
    # shorts
    outlined_rect(img, tx + 1, ty + 11, 10, 7, shorts_color)
    # legs: left leg forward, right leg back
    # left leg
    outlined_rect(img, tx + 2, ty + 18, 3, 7, SKIN)
    # right leg bent back
    outlined_rect(img, tx + 7, ty + 18, 3, 5, SKIN)
    outlined_rect(img, tx + 9, ty + 23, 3, 4, SKIN)
    # shoes
    outlined_rect(img, tx, ty + 25, 6, 4, shoe_color)  # left shoe forward
    hline(img, tx, ty + 28, 6, SHOE_SOLE[:3] + (255,))
    outlined_rect(img, tx + 8, ty + 27, 5, 4, shoe_color)  # right shoe back
    hline(img, tx + 8, ty + 30, 5, SHOE_SOLE[:3] + (255,))


def draw_frame_run_b(img, ox, jersey_color, shorts_color, shoe_color):
    """Right foot forward, mirror of run_a."""
    cx = ox + 24
    head_top = 9
    draw_head(img, cx, head_top, jersey_color)
    tx = cx - 5
    ty = head_top + 10
    # torso slight lean left
    outlined_rect(img, tx - 1, ty, 10, 11, jersey_color)
    draw_number_10(img, tx, ty + 4, NUMBER_COLOR)
    # right arm back
    outlined_rect(img, tx + 10, ty, 3, 7, SKIN)
    # left arm forward
    outlined_rect(img, tx - 3, ty - 1, 3, 8, SKIN)
    # shorts
    outlined_rect(img, tx - 1, ty + 11, 10, 7, shorts_color)
    # legs: right leg forward, left leg back
    outlined_rect(img, tx + 4, ty + 18, 3, 7, SKIN)
    outlined_rect(img, tx, ty + 18, 3, 5, SKIN)
    outlined_rect(img, tx - 2, ty + 23, 3, 4, SKIN)
    # shoes
    outlined_rect(img, tx + 2, ty + 25, 6, 4, shoe_color)
    hline(img, tx + 2, ty + 28, 6, SHOE_SOLE[:3] + (255,))
    outlined_rect(img, tx - 3, ty + 27, 5, 4, shoe_color)
    hline(img, tx - 3, ty + 30, 5, SHOE_SOLE[:3] + (255,))


def draw_frame_jump(img, ox, jersey_color, shorts_color, shoe_color):
    """Both feet off ground, knees bent, arms spread wide."""
    cx = ox + 24
    head_top = 4
    draw_head(img, cx, head_top, jersey_color)
    tx = cx - 5
    ty = head_top + 10
    # torso
    outlined_rect(img, tx, ty, 10, 11, jersey_color)
    draw_number_10(img, tx + 1, ty + 4, NUMBER_COLOR)
    # arms spread wide
    outlined_rect(img, tx - 6, ty, 6, 4, SKIN)
    outlined_rect(img, tx + 10, ty, 6, 4, SKIN)
    # shorts
    outlined_rect(img, tx, ty + 11, 10, 6, shorts_color)
    # legs bent (knees up)
    # thighs angled outward
    outlined_rect(img, tx + 1, ty + 17, 3, 5, SKIN)
    outlined_rect(img, tx + 6, ty + 17, 3, 5, SKIN)
    # calves angling inward/down
    outlined_rect(img, tx, ty + 22, 3, 5, SKIN)
    outlined_rect(img, tx + 7, ty + 22, 3, 5, SKIN)
    # shoes (pulled up)
    outlined_rect(img, tx - 1, ty + 27, 5, 4, shoe_color)
    hline(img, tx - 1, ty + 30, 5, SHOE_SOLE[:3] + (255,))
    outlined_rect(img, tx + 6, ty + 27, 5, 4, shoe_color)
    hline(img, tx + 6, ty + 30, 5, SHOE_SOLE[:3] + (255,))


def draw_frame_shoot(img, ox, jersey_color, shorts_color, shoe_color):
    """Arms raised above head, ball release."""
    cx = ox + 24
    head_top = 5
    draw_head(img, cx, head_top, jersey_color)
    tx = cx - 5
    ty = head_top + 10
    # torso (slightly stretched up)
    outlined_rect(img, tx, ty, 10, 12, jersey_color)
    draw_number_10(img, tx + 1, ty + 5, NUMBER_COLOR)
    # both arms raised
    # left arm up-left
    outlined_rect(img, tx - 2, ty - 4, 3, 8, SKIN)
    # right arm up-right (shooting)
    outlined_rect(img, tx + 9, ty - 6, 3, 10, SKIN)
    # ball (orange circle, 5x5 at top right)
    ball_x = tx + 10
    ball_y = ty - 10
    outlined_rect(img, ball_x, ball_y, 6, 6, (230, 100, 20, 255))
    put(img, ball_x + 2, ball_y + 1, (200, 80, 10, 255))
    put(img, ball_x + 1, ball_y + 3, (200, 80, 10, 255))
    put(img, ball_x + 4, ball_y + 3, (200, 80, 10, 255))
    # shorts
    outlined_rect(img, tx, ty + 12, 10, 7, shorts_color)
    # legs standing
    outlined_rect(img, tx + 1, ty + 19, 3, 9, SKIN)
    outlined_rect(img, tx + 6, ty + 19, 3, 9, SKIN)
    # shoes
    outlined_rect(img, tx, ty + 28, 5, 4, shoe_color)
    hline(img, tx, ty + 31, 5, SHOE_SOLE[:3] + (255,))
    outlined_rect(img, tx + 5, ty + 28, 5, 4, shoe_color)
    hline(img, tx + 5, ty + 31, 5, SHOE_SOLE[:3] + (255,))


def draw_frame_dunk(img, ox, jersey_color, shorts_color, shoe_color):
    """One arm fully extended above, body leaning forward/up."""
    cx = ox + 22
    head_top = 2
    draw_head(img, cx, head_top, jersey_color)
    tx = cx - 5
    ty = head_top + 10
    # torso leaning right
    outlined_rect(img, tx + 2, ty, 10, 11, jersey_color)
    draw_number_10(img, tx + 3, ty + 4, NUMBER_COLOR)
    # right arm fully extended upward
    outlined_rect(img, tx + 14, ty - 9, 3, 12, SKIN)
    # left arm out to side
    outlined_rect(img, tx - 2, ty + 2, 5, 3, SKIN)
    # shorts
    outlined_rect(img, tx + 2, ty + 11, 10, 7, shorts_color)
    # legs (one up, one trailing)
    outlined_rect(img, tx + 4, ty + 18, 3, 7, SKIN)
    outlined_rect(img, tx + 8, ty + 18, 3, 5, SKIN)
    outlined_rect(img, tx + 10, ty + 23, 3, 4, SKIN)
    # shoes
    outlined_rect(img, tx + 2, ty + 25, 5, 4, shoe_color)
    hline(img, tx + 2, ty + 28, 5, SHOE_SOLE[:3] + (255,))
    outlined_rect(img, tx + 9, ty + 27, 5, 4, shoe_color)
    hline(img, tx + 9, ty + 30, 5, SHOE_SOLE[:3] + (255,))
    # ball at extended hand
    bx = tx + 14
    by = ty - 12
    outlined_rect(img, bx, by, 6, 6, (230, 100, 20, 255))
    put(img, bx + 2, by + 1, (200, 80, 10, 255))


def draw_frame_knockdown(img, ox, jersey_color, shorts_color, shoe_color):
    """Lying flat on ground horizontally."""
    # body is horizontal, drawn near bottom of frame
    base_y = 52
    bx = ox + 4
    # shoes (leftmost = feet)
    outlined_rect(img, bx, base_y - 5, 6, 5, shoe_color)
    hline(img, bx, base_y - 1, 6, SHOE_SOLE[:3] + (255,))
    # legs
    outlined_rect(img, bx + 6, base_y - 4, 7, 4, SKIN)
    # shorts
    outlined_rect(img, bx + 13, base_y - 5, 8, 5, shorts_color)
    # torso
    outlined_rect(img, bx + 21, base_y - 5, 10, 5, jersey_color)
    draw_digit(img, DIGIT_1, bx + 23, base_y - 4, NUMBER_COLOR)
    # arm flopped down
    outlined_rect(img, bx + 24, base_y, 7, 3, SKIN)
    # head at right end
    outlined_rect(img, bx + 31, base_y - 7, 9, 9, SKIN)
    rect(img, bx + 32, base_y - 6, 7, 3, HAIR)
    put(img, bx + 33, base_y - 2, OUTLINE)
    put(img, bx + 37, base_y - 2, OUTLINE)
    # x eyes (knocked out)
    put(img, bx + 33, base_y - 2, OUTLINE)
    put(img, bx + 37, base_y - 2, OUTLINE)
    # stars above head
    for sx in [bx + 31, bx + 35, bx + 39]:
        put(img, sx, base_y - 10, (255, 220, 0, 255))
        put(img, sx + 1, base_y - 11, (255, 220, 0, 255))


def draw_frame_on_fire(img, ox, jersey_color, shorts_color, shoe_color):
    """Idle pose with flame aura around the player."""
    # draw fire aura first (behind player)
    cx = ox + 24
    # flame columns rising from feet
    flame_base_y = 57
    fire_cols = [
        (cx - 8, flame_base_y, 5, FIRE_ORANGE),
        (cx - 4, flame_base_y - 4, 4, FIRE_YELLOW),
        (cx,     flame_base_y - 6, 4, FIRE_ORANGE),
        (cx + 4, flame_base_y - 3, 4, FIRE_RED),
        (cx + 8, flame_base_y - 1, 5, FIRE_ORANGE),
    ]
    for fx, fy, fh, fc in fire_cols:
        for i in range(fh):
            alpha = int(fc[3] * (1.0 - i / fh))
            c = (fc[0], fc[1], fc[2], alpha)
            put(img, fx, fy - i, c)
            put(img, fx + 1, fy - i, c)

    # side glow halos
    for gy in range(10, 55, 2):
        put(img, cx - 12, gy, (255, 140, 0, 60))
        put(img, cx + 12, gy, (255, 140, 0, 60))

    # draw the player on top
    head_top = 10
    draw_head(img, cx, head_top, jersey_color)
    draw_body_idle(img, cx, head_top + 10, jersey_color, shorts_color, shoe_color)

    # flame crown above head
    for fx_off, fy_off in [(-3, 8), (0, 6), (3, 8), (-6, 10), (6, 10)]:
        fy = head_top - 2 + fy_off
        fx = cx + fx_off
        put(img, fx, fy, FIRE_ORANGE)
        put(img, fx, fy - 1, FIRE_YELLOW)
        put(img, fx, fy - 2, (255, 220, 0, 120))


FRAME_DRAWERS = [
    draw_frame_idle,
    draw_frame_run_a,
    draw_frame_run_b,
    draw_frame_jump,
    draw_frame_shoot,
    draw_frame_dunk,
    draw_frame_knockdown,
    draw_frame_on_fire,
]


def make_sheet(jersey_color, shorts_color, shoe_color, output_path):
    sheet = Image.new("RGBA", (SHEET_W, SHEET_H), TRANSPARENT)
    for i, draw_fn in enumerate(FRAME_DRAWERS):
        frame = Image.new("RGBA", (FRAME_W, FRAME_H), TRANSPARENT)
        draw_fn(frame, 0, jersey_color, shorts_color, shoe_color)
        sheet.paste(frame, (i * FRAME_W, 0))
    sheet.save(output_path, "PNG")
    print(f"Saved: {output_path}")


# Team 0 — Blue (Seirin) #1549D9, white shorts, white shoes
SEIRIN_BLUE = (21, 73, 217, 255)
SEIRIN_SHORTS = (21, 73, 217, 255)

# Team 1 — Red (Touou) #D91515, dark shorts, black shoes
TOUOU_RED = (217, 21, 21, 255)
TOUOU_SHORTS = (180, 15, 15, 255)

OUT_DIR = "/Users/xsab020/projects/personal/kuroko-jam/assets/sprites"

make_sheet(SEIRIN_BLUE, SEIRIN_SHORTS, SHOE_WHITE, f"{OUT_DIR}/player_team0.png")
make_sheet(TOUOU_RED,   TOUOU_SHORTS,  SHOE_BLACK, f"{OUT_DIR}/player_team1.png")
print("Done.")
