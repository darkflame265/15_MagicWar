"""East-facing robe inpaint pilot. Preserve canonical pixels outside the mask."""
from pathlib import Path
from PIL import Image, ImageDraw
import numpy as np
from scipy import ndimage as ndi

# Coordinates on original 192px canvas; protect hood, face, hands and feet.
POLYGON=((12,106),(39,98),(63,99),(83,109),(91,124),(88,139),(73,155),(60,166),(13,167),(8,142))
# Upper body can be redrawn as a coherent pose; keep lower robe and feet fixed.
# Include free space around the hood to permit a small lean without clipping.
UPPER_POLYGON=((21,3),(151,3),(157,77),(145,104),(133,120),(103,128),(77,122),(51,116),(30,103),(17,77))
# East anticipation: leave the defining face opening, frontal gold rim,
# chest emblem, hands and feet untouched. Allow rear hood and mantle/robe
# to change shape, with room for the trailing silhouette.
EFFORT_POLYGON=((38,3),(113,3),(144,18),(148,80),(146,122),(120,152),(74,164),(17,164),(12,115),(38,82),(38,48))
EFFORT_PROTECTED=((115,19),(151,23),(153,98),(135,125),(109,129),(98,112),(104,91),(102,78),(113,57),(117,44))
# Southeast canonical crop has the trailing cloak on the left but the
# visible hand is farther left than on east. Leave the hand/front panel intact.
SE_ROBE_POLYGON=((13,113),(36,104),(52,101),(65,105),(70,113),(69,128),(78,140),(71,158),(53,169),(16,169),(9,145))
PROFILES={"robe":POLYGON,"upper":UPPER_POLYGON,"effort":EFFORT_POLYGON,"robe_southeast":SE_ROBE_POLYGON}
BACKGROUND=(145,145,145)

def media(original,profile="robe"):
    if original.size!=(192,192):
        raise ValueError("expected canonical 192px sprite")
    original=original.convert("RGBA")
    from robe_direction_profiles import POLYGONS as DIRECTION_POLYGONS, direction_mask
    if profile.startswith("robe_") and profile[5:] in DIRECTION_POLYGONS:
        mask=direction_mask(profile[5:])
    else:
        mask=Image.new("L",(192,192))
        draw=ImageDraw.Draw(mask)
        draw.polygon(PROFILES[profile],fill=255)
        if profile=="effort":draw.polygon(EFFORT_PROTECTED,fill=0)
    guide=Image.new("RGBA",original.size,(*BACKGROUND,255))
    guide.alpha_composite(original)
    return guide.convert("RGB").resize((768,768),Image.Resampling.LANCZOS),mask.resize((768,768),Image.Resampling.NEAREST).convert("RGB"),mask

def prepare_media(job,profile="robe"):
    job=Path(job)
    with Image.open(job/"direction.png") as original:
        guide,mask,_=media(original,profile)
    for name,im in (("masked_guide.png",guide),("edit_mask.png",mask)):
        with (job/name).open("xb") as f:im.save(f,format="PNG")

def verify_media(job,profile="robe"):
    job=Path(job)
    with Image.open(job/"direction.png") as original:
        guide,mask,_=media(original,profile)
    for name,im in (("masked_guide.png",guide),("edit_mask.png",mask)):
        with Image.open(job/name) as actual:
            if actual.mode!=im.mode or actual.size!=im.size or actual.tobytes()!=im.tobytes():
                raise ValueError("masked input not derived from exact canonical crop: "+name)

def preserve(original,candidate,profile="robe"):
    """Blend only inside edit mask, preserving exact RGBA outside.
    No moved or warped original pixels. Generated pixels are reviewed separately.
    """
    if original.size!=(192,192) or candidate.size!=(192,192):
        raise ValueError("expected 192px aligned sprites")
    original=original.convert("RGBA")
    candidate=candidate.convert("RGBA")
    _,_,mask=media(original,profile)
    editable=np.asarray(mask)>0
    weights=np.clip(ndi.distance_transform_edt(editable)/3.,0,1)[...,None]
    a=np.asarray(original,dtype=np.float32)/255
    b=np.asarray(candidate,dtype=np.float32)/255
    alpha=a[...,3:]* (1-weights)+b[...,3:]*weights
    color=(a[...,:3]*a[...,3:]*(1-weights)+b[...,:3]*b[...,3:]*weights)/np.maximum(alpha,1e-6)
    result=np.rint(np.clip(np.concatenate((color,alpha),axis=2),0,1)*255).astype(np.uint8)
    original_bytes=np.asarray(original)
    result[~editable]=original_bytes[~editable]
    changed=np.any(result!=original_bytes,axis=2)
    return Image.fromarray(result,"RGBA"),{"protected_pixels":int((~editable).sum()),"protected_changed":int((changed&~editable).sum()),"editable_changed":int((changed&editable).sum()),"mask_pixels":int(editable.sum())}

def clean_detached_fringe(original,candidate,profile="robe"):
    """Remove only tiny detached translucent islands inside the edit mask.
    Never touch protected RGBA, opaque components or the principal silhouette.
    """
    if original.size!=(192,192) or candidate.size!=(192,192):
        raise ValueError("expected aligned player sprites")
    _,_,mask=media(original,profile)
    editable=np.asarray(mask)>0
    pixels=np.array(candidate.convert("RGBA"))
    alpha=pixels[:,:,3]
    labels,n=ndi.label(alpha>=16,structure=np.ones((3,3)))
    if not n:raise ValueError("empty sprite")
    sizes=np.bincount(labels.ravel());sizes[0]=0
    main=labels==sizes.argmax()
    distance=ndi.distance_transform_edt(~main)
    remove=np.zeros_like(editable)
    islands=0
    for k in np.flatnonzero(sizes):
        if k==sizes.argmax() or sizes[k]>32:continue
        region=labels==k
        if not editable[region].all() or alpha[region].max()>=128 or distance[region].min()<3:continue
        fringe=ndi.binary_dilation(region,structure=np.ones((3,3)),iterations=1)
        remove|=region|(fringe & editable & (alpha>0)&(alpha<16)&(distance>=2))
        islands+=1
    removed=int(remove.sum())
    pixels[remove]=0
    return Image.fromarray(pixels,"RGBA"),{"removed_islands":islands,"removed_pixels":removed}
