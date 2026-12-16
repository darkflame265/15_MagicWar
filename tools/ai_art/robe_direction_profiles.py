"""Direction-specific, independently reviewed robe-only edit regions.

Coordinates refer to the original 192px canonical cells, never mirrored art.
These are candidate edit boundaries, not approval of generated sprites.
"""
from PIL import Image, ImageDraw

# Preserve face, mantle, hands, central ornaments, and feet. Limit edits to
# lower outer robe panels and adjacent empty silhouette space.
POLYGONS = {
    "south": (
        ((20,127),(40,117),(54,121),(61,136),(70,145),(66,158),(49,166),(21,166),(12,146)),
        ((132,131),(142,119),(155,118),(171,129),(179,147),(169,166),(141,166),(128,153)),
    ),
    "southwest": (
        ((105,126),(121,105),(141,103),(160,113),(178,136),(181,157),(162,169),(132,168),(117,153)),
    ),
    "west": (
        ((109,120),(128,101),(150,102),(166,113),(184,139),(182,158),(163,169),(137,167),(120,153)),
    ),
    "northwest": (
        ((104,117),(122,107),(143,102),(161,116),(179,145),(178,162),(157,170),(130,166),(116,153)),
    ),
    "north": (
        ((20,121),(39,111),(56,116),(67,135),(77,149),(73,163),(47,169),(22,163),(12,145)),
        ((115,149),(126,134),(136,116),(153,111),(171,122),(181,145),(170,164),(145,169),(119,163)),
    ),
    "northeast": (
        ((12,139),(27,116),(48,104),(68,103),(88,114),(100,137),(83,153),(61,169),(32,169),(15,158)),
    ),
}


def direction_mask(direction):
    mask = Image.new("L", (192, 192))
    draw = ImageDraw.Draw(mask)
    for polygon in POLYGONS[direction]:
        draw.polygon(polygon, fill=255)
    return mask
