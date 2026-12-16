import unittest
from PIL import Image,ImageDraw
from normalize_sprite import matte,align

class NormalizeSpriteTests(unittest.TestCase):
    def fixture(self):
        im=Image.new("RGB",(768,768),(145,145,145))
        d=ImageDraw.Draw(im)
        d.rounded_rectangle((140,48,550,704),radius=40,fill=(35,44,81))
        d.rectangle((230,210,450,245),fill=(190,143,64))
        d.rectangle((300,350,330,380),fill=(145,145,145))
        return im

    def test_matte_and_pivot(self):
        result,info=matte(self.fixture())
        self.assertEqual(result.getpixel((0,0))[3],0)
        self.assertEqual(result.getpixel((400,300)),(35,44,81,255))
        self.assertEqual(result.getpixel((310,360)),(145,145,145,255))
        frame,box=align(result)
        self.assertEqual(frame.size,(192,192))
        self.assertEqual(box,[35,12,138,176])
        _,translated=align(result,(2,-1))
        self.assertEqual(translated,[37,11,140,175])

    def test_masked_exact_pixels(self):
        from masked_sprite import preserve,media
        import numpy as np
        original=Image.new("RGBA",(192,192),(35,44,81,255))
        candidate=Image.new("RGBA",(192,192),(99,60,40,255))
        result,stats=preserve(original,candidate)
        _,_,mask=media(original)
        outside=np.asarray(mask)==0
        self.assertTrue(np.array_equal(np.asarray(result)[outside],np.asarray(original)[outside]))
        self.assertEqual(stats["protected_changed"],0)
        self.assertGreater(stats["editable_changed"],0)
        self.assertEqual(result.getpixel((50,125)),(99,60,40,255))

    def test_detached_fringe_preserves_opaque_and_protected(self):
        from masked_sprite import clean_detached_fringe
        original=Image.new("RGBA",(192,192))
        candidate=original.copy()
        d=ImageDraw.Draw(candidate)
        d.rectangle((65,105,125,160),fill=(35,44,81,255))
        d.rectangle((44,158,47,160),fill=(120,100,80,85))
        d.point((44,157),fill=(120,100,80,7))
        d.point((40,150),fill=(120,100,80,255))
        d.point((44,30),fill=(120,100,80,85))
        result,stats=clean_detached_fringe(original,candidate)
        self.assertEqual(stats["removed_islands"],1)
        self.assertEqual(stats["removed_pixels"],13)
        self.assertEqual(result.getpixel((44,158)),(0,0,0,0))
        self.assertEqual(result.getpixel((40,150)),candidate.getpixel((40,150)))
        self.assertEqual(result.getpixel((44,30)),candidate.getpixel((44,30)))
        self.assertEqual(result.getpixel((65,105)),candidate.getpixel((65,105)))

    def test_nonuniform_and_multiple(self):
        im=self.fixture()
        ImageDraw.Draw(im).rectangle((0,0,200,20),fill=(25,20,20))
        with self.assertRaises(ValueError):matte(im)
        im=self.fixture()
        ImageDraw.Draw(im).rectangle((630,200,740,400),fill=(20,30,40))
        with self.assertRaises(ValueError):matte(im)
        with self.assertRaises(ValueError):align(self.fixture().convert("RGBA"),(15,0))

if __name__=="__main__":unittest.main()
