"""Independent east anticipation pose sketch, conditioning only, never an asset."""
from pathlib import Path
from PIL import Image, ImageDraw

def sketch():
    # Draw a new intended silhouette by hand on a fixed canvas. No source pixel
    # transforms; geometry is a pose instruction, not final rendered art.
    im=Image.new("RGB",(192,192),(145,145,145))
    d=ImageDraw.Draw(im)
    navy=(49,46,70);gold=(181,139,75);blue=(47,69,112);dark=(25,23,34)
    # Fixed feet/lower-body anchor, torso angles to the right.
    d.polygon([(76,150),(112,146),(121,169),(112,177),(77,177)],fill=dark)
    d.polygon([(73,99),(113,94),(128,146),(112,164),(72,168),(35,159),(24,145),(53,124)],fill=navy)
    d.line([(24,145),(35,159),(72,168),(112,164),(128,146)],fill=gold,width=5)
    # Head leads the shoulders, face opening remains narrow in right profile.
    d.polygon([(71,36),(87,24),(113,23),(139,38),(151,52),(135,68),(124,87),(108,86),(78,74),(66,57)],fill=navy)
    d.polygon([(139,39),(151,52),(135,68),(124,87),(117,84),(132,63)],fill=gold)
    d.polygon([(148,55),(143,72),(128,79),(132,66)],fill=dark)
    d.ellipse((137,63,141,66),fill=(224,183,92))
    d.polygon([(76,82),(110,84),(128,90),(115,103),(85,107),(65,98)],fill=blue)
    d.line([(65,98),(85,107),(115,103),(128,90)],fill=gold,width=4)
    d.ellipse((114,106,125,118),fill=(170,130,86))
    d.polygon([(125,99),(132,106),(126,113),(119,106)],fill=gold)
    return im.resize((768,768),Image.Resampling.NEAREST)

def prepare_layout(job):
    with (Path(job)/"pose_layout.png").open("xb") as f:sketch().save(f,format="PNG")

def verify_layout(job):
    with Image.open(Path(job)/"pose_layout.png") as im:
        expected=sketch()
        if im.mode!=expected.mode or im.size!=expected.size or im.tobytes()!=expected.tobytes():
            raise ValueError("pose layout changed")
