"""Draw the original pixel sprites used by the Defold mesh atlas."""
from pathlib import Path
from PIL import Image, ImageDraw

atlas = Image.new("RGBA", (256, 32))
for i in range(8):
    sprite = Image.new("RGBA", (32, 32))
    d = ImageDraw.Draw(sprite)
    if i < 2:
        # A pointed abdomen, mandibles and six alternating legs read at map scale.
        stride=2 if i else -2
        for side in (-1,1):
            for j,y in enumerate((11,16,21)):
                step=stride if (j+(side==1))%2 else -stride
                d.line([(16+side*5,y),(16+side*11,y-3+step),
                        (16+side*14,y+step)],fill="#462033",width=4)
                d.line([(16+side*6,y),(16+side*11,y-3+step)],
                       fill="#c15a65",width=2)
        d.polygon([(10,8),(9,2),(14,6),(18,6),(23,2),(22,9),
                   (24,14),(21,23),(16,30),(11,23),(8,14)],fill="#351d30")
        d.polygon([(10,12),(15,10),(15,25),(12,21)],fill="#b84659")
        d.polygon([(17,10),(22,12),(20,21),(17,25)],fill="#90384e")
        d.line([(11,11),(14,9),(18,9),(21,11)],fill="#e08373",width=2)
        d.line([(12,14),(14,16)],fill="#cf6667",width=2)
    elif i in (2, 3):
        d.polygon([(4,8),(9,3),(24,3),(29,8),(29,25),(24,29),(8,29),(3,24)],
                  fill="#19292b", outline="#d7b17a", width=2)
        d.rectangle((8,8,24,24), fill="#65564b", outline="#ab896a")
        if i == 2:
            d.line([(7,12),(10,7),(16,5),(22,7),(26,12)], fill="#edb975", width=3)
            d.line([(7,12),(16,18),(26,12)], fill="#e5cfac")
            d.rectangle((14,3,17,24), fill="#9e593d")
            d.polygon([(13,7),(16,2),(19,7)], fill="#fff3bd")
        else:
            d.polygon([(16,2),(24,14),(21,25),(10,25),(7,14)],
                      fill="#7ee2e7", outline="#205d6b", width=2)
            d.polygon([(16,5),(13,16),(16,24),(21,16)], fill="#dcfff6")
    elif i == 4:
        d.ellipse((4,4,27,27), fill="#2e6873", outline="#296172", width=2)
        d.ellipse((8,8,23,23), fill="#9df8dc")
        d.rectangle((13,11,18,19), fill="#f3fff1")
    elif i == 5:
        d.rectangle((2,2,29,29), fill="#2f3936", outline="#bd9a61", width=2)
        d.rectangle((5,5,26,26), fill="#967c57", outline="#f1ce88")
        d.polygon([(7,12),(12,7),(20,7),(25,12),(25,20),(20,25),(12,25),(7,20)],
                  fill="#3c5a54", outline="#30453d", width=2)
        for x, y in [(5,5),(22,5),(5,22),(22,22)]:
            d.rectangle((x,y,x+4,y+4), fill="#caab73", outline="#584a41")
        d.polygon([(12,12),(20,12),(20,18),(16,22),(12,18)], fill="#e8be76", outline="#303733")
    elif i == 6:
        d.ellipse((1,1,30,30), fill="#3d293b", outline="#865775", width=2)
        d.ellipse((6,6,25,25), fill="#662d51", outline="#b25b7b", width=2)
        d.polygon([(14,5),(18,12),(16,15),(22,22),(16,24),(12,20),(13,16),(9,12)], fill="#ef8a82")
        d.point([(3,13),(25,9),(19,28),(8,24),(28,17)], fill="#de7a8c")
    else:
        for j, color in enumerate(("#f8dc9a","#e88079","#86edd2","#83cdec","#b891d3","#eed5ac","#293739","#1d2126")):
            d.rectangle((j*4,0,j*4+3,31), fill=color)
    atlas.paste(sprite, (32*i, 0))
atlas.save(Path(__file__).resolve().parents[1] / "assets" / "atlas.png")
assets = Path(__file__).resolve().parents[1] / "assets"
for tile, name in ((2,"bolt"),(3,"crystal")):
    atlas.crop((tile*32,0,(tile+1)*32,32)).save(assets/(name+".png"))
for name in ("wall","reinforce","slow"):
    icon = Image.new("RGBA",(32,32))
    d = ImageDraw.Draw(icon)
    if name == "wall":
        for row in range(3):
            for x in range(2+row%2*4,27,9):
                d.rectangle((x,7+row*6,x+7,11+row*6),fill="#c59e80",outline="#796356")
                d.line((x,7+row*6,x+6,7+row*6),fill="#efd2a5")
    elif name == "reinforce":
        d.polygon([(4,4),(27,4),(26,20),(16,29),(6,21)],fill="#486877",outline="#e8bb78",width=2)
        d.line([(10,17),(16,10),(22,17)],fill="#f5dcad",width=3)
    else:
        d.ellipse((3,3,28,28),outline="#75cacc",width=2)
        d.arc((7,7,24,24),20,300,fill="#d1eddb",width=2)
        d.line([(16,9),(14,16),(20,19)],fill="#a3eed9",width=2)
    icon.save(assets/(name+".png"))
