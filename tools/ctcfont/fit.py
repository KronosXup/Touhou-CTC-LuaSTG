"""20 × 21 的亮笔画对齐。只改已有字图内的亮度，外侧包边保持原状。"""


def separate(cell, char, style):
    if style != "normal" or cell.size != (20, 21) or char not in "钟铃银锁错镜镰识说调续弹":
        return cell
    cell = cell.copy()

    def gap(y, xs, q=64, ink=False):
        for x in xs:
            r, _g, _b, a = cell.getpixel((x, y))
            if a < 180:
                continue
            z = (max if ink else min)(r, q)
            cell.putpixel((x, y), (z, z, min(z + 2, 255), a))

    def pen(y, xs, q=209):
        gap(y, xs, q, True)

    if char in "钟铃银镜锁":
        # 三横不要在像素栅格上串进右半部。提起长横，保持竖提的连贯。
        for y in (7, 8, 9, 10, 11, 12):
            gap(y, [8], 54)
        gap(11, [4, 6, 7], 60)
        pen(9, [4, 5, 6, 7], 202)
        gap(10, [4, 6, 7], 74)
    if char == "镜":
        # 立下的日，分两格。提尖与儿的撇让开一格。
        gap(7, [11, 12], 50)
        gap(8, [11, 12], 42)
        pen(9, range(9, 16), 218)
        pen(11, range(10, 15), 215)
        for y in (10, 12):
            gap(y, [10, 11, 12, 13], 52)
        pen(13, [10, 11, 12, 13], 212)
        gap(15, [8], 44)
    if char == "错":
        gap(11, [7], 45)
    if char == "铃":
        gap(12, [9], 40)
        gap(10, [9, 14], 53)
        gap(11, range(10, 14), 42)
        gap(13, [12, 13], 48)
        gap(15, [13], 70)
    if char == "识":
        gap(12, [9, 10], 55)
        gap(15, [6], 42)
        gap(14, [7], 56)
    if char == "说":
        gap(15, [7], 59)
        gap(12, [11], 80)
        gap(7, [9], 80)
    if char == "调":
        gap(13, [8], 48)
        gap(14, [7], 64)
        for y in (7, 9):
            gap(y, [10, 11, 13, 14], 56)
        pen(8, [11, 13])
        gap(13, [12], 45)
    if char == "银":
        for y in (12, 13, 14):
            gap(y, [8], 52)
        gap(15, [7], 54)
        pen(14, [7])
        gap(9, [11, 12], 60)
        gap(7, [11, 12], 53)
    if char == "错":
        for y in (9, 10):
            gap(y, [11, 12], 64)
        for y in (13, 15):
            gap(y, [11, 12, 13], 57)
        pen(12, range(10, 15))
        pen(14, [11, 12, 13])
        gap(11, [11, 12, 13], 121)
    if char == "镰":
        # 在广下留一道暗线，兼的两竖中间在横画之间留隙。
        gap(7, [10, 11, 12, 13, 14, 15], 50)
        pen(6, range(10, 16))
        gap(8, [10, 12, 13, 15], 54)
        for y in (9, 10, 11, 12, 13, 14):
            gap(y, [10], 69)
        for y in (10, 12):
            gap(y, [11, 13, 15], 49)
        gap(13, [15], 72)
        for y in (14, 15, 16):
            gap(y, [13], 59)
        pen(13, [11, 12, 13, 14])
        gap(12, [8], 65)
        gap(11, [8], 65)
    if char == "续":
        for y in (8, 9, 12, 13):
            gap(y, [8], 57)
        gap(7, [10, 11, 13, 14], 61)
        gap(11, [11], 43)
        gap(12, [11, 14, 15], 60)
        gap(14, [10, 14], 55)
    if char == "弹":
        for y in (6, 7, 13, 14):
            gap(y, [8], 66)
        gap(7, [10, 11, 13, 14], 58)
        pen(8, range(9, 16), 185)
        for y in (9, 11):
            gap(y, [10, 11, 13, 14], 59)
        pen(10, range(9, 16))
        pen(12, range(9, 16), 190)
        gap(13, [9, 10, 11, 13, 14, 15, 16, 17], 63)
        pen(14, [8, 9, 10, 11, 12, 13, 14, 15, 16], 216)
    return cell
