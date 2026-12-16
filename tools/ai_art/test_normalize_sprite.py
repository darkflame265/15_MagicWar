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

    def test_nonuniform_and_multiple(self):
        im=self.fixture()
        ImageDraw.Draw(im).rectangle((0,0,200,20),fill=(25,20,20))
        with self.assertRaises(ValueError):matte(im)
        im=self.fixture()
        ImageDraw.Draw(im).rectangle((630,200,740,400),fill=(20,30,40))
        with self.assertRaises(ValueError):matte(im)
        with self.assertRaises(ValueError):align(self.fixture().convert("RGBA"),(15,0))

if __name__=="__main__":unittest.main()
