import tempfile
import unittest
from pathlib import Path
from PIL import Image
from import_asset import import_asset

class ImportTests(unittest.TestCase):
    def test_roundtrip_and_guards(self):
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp)
            source=root/"input.png"
            im=Image.new("RGBA",(7,9),(11,22,33,0))
            im.putpixel((3,4),(100,200,50,128))
            im.save(source)
            import_asset(source,"art/test.webp",root=root)
            with Image.open(root/"art/test.webp") as output:
                self.assertEqual(output.convert("RGBA").tobytes(),im.tobytes())
            with self.assertRaises(FileExistsError):
                import_asset(source,"art/test.webp",root=root)
            with self.assertRaises(ValueError):
                import_asset(source,"../outside.webp",root=root)
            import_asset(source,"art/test.webp",force=True,root=root)

if __name__=="__main__":
    unittest.main()
