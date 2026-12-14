# Image Coding

We’ll go a little deeper into how images are encoded and why the same photo can take up less space in one format than in another.

## Contents

- [Pixels, channels, and bitmap size](#1-digital-image-representation)
- [Raster and vector](#2-raster-and-vector)
  - [SVG](#svg)
  - [PDF](#pdf)
- [Compression and PNG](#3-image-compression)
- [WebP and how it compares with PNG](#5-webp)
- [JPEG and its artifacts](#6-jpeg)
- [iOS](#7-image-coding-on-ios)
- [Benchmarks](#8-benchmarks)

---

## 1. Digital Image Representation

### A picture is a grid of pixels

Zoom in far enough and the image below looks like a grid of colored squares. Each square shows one **pixel** (one spot in the picture). A **raster image** is an image stored as a grid of pixels. An image that is 768 × 512 pixels has 768 pixels across and 512 rows down.

![A magnified crop with source pixels outlined as large square cells](Assets/pixel-grid.png)

### How a pixel gets its color

**RGB** stands for **red, green, and blue**. Each color has its own **channel** (a number that tells us how much of that color to use). In `RGB(255, 128, 0)`, the red number is at the top of the scale, green is near the middle, and blue is zero. Together they make a shade of orange.

**Bit depth** tells us how many bits (binary digits) we use to store each channel here. In **RGB8**, each channel uses 8 bits, or 1 byte, and can hold any whole number from 0 to 255. That gives three channels × one byte per channel = **3 bytes per pixel**.

Think of a clear sky that gradually changes from deep blue to pale blue. A higher bit depth gives you more shades between the two, so the **gradient** (the gradual change from one color to another) can look smoother.

A **color space** defines which shade each RGB value represents. **sRGB** and **Display P3** are two examples of RGB color spaces. For example, `RGB(255, 0, 0)` means full red in both, but Display P3 defines that red as a more saturated shade.

### How a pixel can be transparent

**RGBA** adds **alpha** (a channel that controls how much of the background shows through). The same orange rectangle is placed over a checkerboard below. At alpha 0 it disappears, at alpha 128 you can see the checks through it, and at alpha 255 it covers the checks underneath.

![The same orange rectangle over a checkerboard at alpha 0, 128, and 255](Assets/alpha-comparison.png)

### How much memory does the grid use?

A **bitmap** is a grid of pixels stored in memory. An **RGBA8** bitmap uses **4 bytes per pixel**, one each for red, green, blue, and alpha. With no extra space between rows, a 768 × 512 bitmap takes `768 × 512 × 4 = 1,572,864 bytes`, or **1.50 MiB** (1 MiB is 1,048,576 bytes). [Apple, iOS Memory Deep Dive](https://developer.apple.com/videos/play/wwdc2018/416/)

---

## 2. Raster and Vector

### Pixels or drawing instructions?

A **raster image** stores the color of each pixel. A photo is a good example. If you make the image twice as wide and twice as tall, it will cover more screen pixels. The app has to fill those extra pixels using the colors it already has.

A **vector image** stores drawing instructions. Imagine saving a curve by writing down where it starts, where it ends, and how it bends. When you make it bigger, the app draws the curve again at the new size. Turning a shape into screen pixels is called **rasterization**.

### What happens when we make the same shape bigger?

![The same circle enlarged as a pixel image on the left and redrawn from vector instructions on the right](Assets/raster-vector-zoom.png)

The green boxes magnify the circle's edge. Compare how each version makes that edge.

- **Left · Pixel image.** The app makes each old pixel bigger. The circle's edge turns into visible square steps.
- **Right · Vector drawing.** The app redraws the circle from its shape instructions. Its edge stays smooth at the larger size.

The main idea is that enlarging a pixel image works with the pixels already there. A vector drawing can be drawn again for the new size.

### SVG

**SVG** stands for **Scalable Vector Graphics**. It is an image format that uses written instructions to describe shapes such as lines, circles, and curves. [W3C SVG paths](https://www.w3.org/TR/SVG2/paths.html)

This SVG draws a black line from the upper left toward the lower right.

![A black line drawn from the upper left toward the lower right](Assets/vector-line.svg)

The `path` element contains the drawing instructions. `M 20 20` starts the line 20 units from the left and 20 units down from the top. `L 100 60` draws to a point 100 units from the left and 60 units down from the top. `stroke` sets the line color. [Open the SVG](Assets/vector-line.svg)

```svg
<path d="M 20 20 L 100 60" fill="none" stroke="black" stroke-width="4"/>
```

### PDF

**PDF** stands for **Portable Document Format**. It is a document format that describes what appears on each page. A page can contain text, photos, and drawing instructions for vector shapes. [ISO 32000-2](https://pdfa.org/resource/iso-32000-2/)

This PDF draws the same line on a page 120 units wide and 80 units high. Positions in this example are measured from the bottom-left corner. [Open the PDF](Assets/vector-line.pdf)

```text
4 w
20 60 m
100 20 l
S
```

`4 w` sets the line width to 4 units. `20 60 m` moves to the starting point, 20 units from the left and 60 units up from the bottom. `100 20 l` draws a line to the point 100 units from the left and 20 units up from the bottom. `S` draws the line in black.

The line starts at the same spot in both examples. On an 80-unit-high page, 20 units down from the top in the SVG is the same spot as 60 units up from the bottom in the PDF.

---

## 3. Image Compression

**Compression** changes how we store an image so the file can take up fewer bytes. It often works because images have patterns. In a patch of sky, for example, neighboring pixels tend to have similar colors.

### Lossless examples

**Lossless** compression gives you back the exact original pixel values.

```text
Original        100  101  102  103
First + changes 100   +1   +1   +1
```

Keep the first value, then store how much each pixel changes from the one before it. Each change is called a **residual**. Starting at 100 and adding 1 three times gives you back 101, 102, and 103. The repeated `+1` values give the compressor a pattern to work with.

```text
Original   240  240  240  240  240  240
Store      6 pixels at 240
```

For a solid background, you can store the value and how many times it appears in a row. This is called **run-length encoding**.

```text
Original   20  40  60  20  40  60
Store      20  40  60  [copy the previous 3 values]
```

A **back-reference** is an instruction to copy a sequence that already appeared. Here it saves you from writing out `20 40 60` a second time.

### Lossy examples

**Lossy** compression makes a smaller file by keeping an approximation of the image.

```text
Original brightness   100  101  102  103  104  105  106  107
Rounded brightness    100  100  100  100  104  104  104  104
Store                 4 pixels at 100, then 4 pixels at 104
```

Rounding makes the row more repetitive. When you reopen the file, the shades between 100 and 104 are gone. On a smooth sky, a jump like this can show up as a visible band. The JPEG section shows what JPEG rounds in practice. [See the gradient comparison](Assets/gradient-errors.png)

```text
Original RGB   (0, 100, 220)   (0, 101, 220)   (0, 102, 220)
Stored color   (0, 101, 220)   (0, 101, 220)   (0, 101, 220)
```

These three similar blues now use one entry in the **palette** (the list of colors the image can use). The green channel changes in the first and third pixels, which can also change how bright they look.

### Compressing Vectors

An SVG stores drawing instructions as text. Say ten black lines all repeat `stroke="black"`. You can put that setting once on a group and let the ten lines use it, so there is less text to save and the picture stays the same.

You can also put the original SVG in a ZIP file. ZIP compresses patterns in the text, and opening it gives you the exact original SVG. Both approaches keep the drawing intact.

---

## 4. PNG

**PNG** stands for **Portable Network Graphics**. It uses lossless compression, so the pixels you get back match the ones you saved. It can also store transparency.

### A row of gray pixels

```text
Original pixels       100  102  104  106
First value + changes 100   +2   +2   +2
```

PNG can turn a row into a list of changes. In this example, it keeps 100 and writes how much each pixel changed from the pixel on its left. This is called the **Sub filter**. PNG can also use the row above when that gives it a better pattern.

### What DEFLATE stores

```text
Filtered bytes   100  2  3  4  2  3  4
DEFLATE tokens   100  2  3  4  [copy 3 bytes from 3 bytes back]
```

In this example, DEFLATE writes the first four values directly. When it sees `2 3 4` again, it writes a copy instruction. The **length** is 3 because there are three bytes to copy. The **distance** is 3 because the earlier `2` is three positions behind where the copy starts. This part is called **LZ77**.

DEFLATE then represents the values and copy instructions as bits. In a block with custom **Huffman codes**, it can give common symbols shorter codes. When you open the PNG, it first expands the copy instructions, then reverses the filter to recover the original pixels. [PNG specification](https://www.w3.org/TR/png/) · [DEFLATE specification](https://www.rfc-editor.org/rfc/rfc1951)

### A Huffman code example

This example uses just three byte values. We label byte `2` as `A`, byte `3` as `B`, and byte `4` as `C`. A real DEFLATE block can have codes for many more symbols, including symbols used by copy instructions.

```text
Symbols     A  A  B   A  C   A
Bit codes   0  0  10  0  11  0
Stored      00100110
```

`A` appears four times, so it gets the shortest code, `0`. The less common `B` and `C` get `10` and `11`. Together they take 8 bits, compared with 12 bits if each symbol used two bits. That count excludes the space needed to store the code table.

Using this example's code table, the decoder reads the bits without spaces. A `0` is a complete code for `A`. A `1` starts a two-bit code, so the decoder reads one more bit to tell `B` (`10`) from `C` (`11`). No complete code is the beginning of another, so the decoder knows when to stop reading each code.

---

## 5. WebP

WebP gives you two ways to store an image. **Lossless WebP (VP8L)** restores the original pixel values. **Lossy WebP (VP8)** can simplify some detail to save more space.

### How lossless WebP can make a smaller file than PNG

Like PNG, lossless WebP can store differences. It has more ways to find a pattern, including looking at how the red, green, and blue values change together. Here is an example of a step it can use.

```text
Original RGB     (102, 100, 103)   (112, 110, 113)
Subtract green   (  2, 100,   3)   (  2, 110,   3)
```

Keep green as it is. Subtract it from red and blue. In the example, both pixels now have the same red and blue differences, so the encoder sees more repetition. When opening the file, add green back to red and blue to get the original colors. WebP can use this type of color step alongside pixel prediction and references to repeated colors. PNG's row filters work across nearby bytes, so it handles these patterns differently. [WebP lossless specification](https://www.rfc-editor.org/rfc/rfc9649.html#section-3.5)

### Another lossless technique: a color table

Imagine an icon that uses only white, green, and black.

```text
Color table   0 = white    1 = green    2 = black
Original row  white  green  green  black  white
Color numbers   0      1      1      2      0
```

WebP can store each color once in a table and use its number for each pixel. When the file is opened, number `1` becomes the exact original green again. Subtract Green uses similarities between channels within a pixel. A color table uses the fact that different pixels can share the same color. [WebP color indexing](https://www.rfc-editor.org/rfc/rfc9649.html#section-3.5.4)

### How lossy WebP saves space

**Where does the first guess come from?** At the top-left corner, there are no pixels above or to the left. In one VP8 prediction mode, encoder and decoder both know to start with a default guess of `128`. If the correction recovered from the file is `−28`, the result is `128 − 28 = 100`. The next part of the image can use that `100` to make its own guess and apply its own correction. [VP8 prediction rules](https://datatracker.ietf.org/doc/html/rfc6386#section-12.2)

```text
Guess from nearby pixels   100
Original pixel             101
Correction needed           +1
```

If the file keeps the correction `+1`, the decoder adds it to the guess and gets **101**. If the file leaves out that tiny correction, the decoder gets **100**. The image changes slightly, and the file has less detail to store.

This example shows the idea with one pixel. WebP makes guesses for small groups of pixels and rounds numbers that describe the corrections across each group. [VP8 specification](https://datatracker.ietf.org/doc/html/rfc6386)

### Measured PNG and WebP sizes

| Same source image | PNG | Lossless WebP | Lossy WebP, quality 75 |
| --- | ---: | ---: | ---: |
| Photo | 646,574 bytes | 410,142 bytes | 60,450 bytes |
| Gradient | 2,207 bytes | 428 bytes | 2,002 bytes |

Both lossless formats reproduced every RGB pixel in these examples. The lossless WebP gradient was **about one-fifth the size of the PNG** and was also smaller than the lossy WebP in this run. The gradient changes smoothly, which gives the lossless encoder patterns it can store efficiently. Lossy WebP saved much more space on the photo by allowing changes to the pixels. The result depends on the image and encoder settings. [See the full benchmark](#8-benchmarks)

---

## 6. JPEG

**JPEG** stands for **Joint Photographic Experts Group**. In the benchmark, the same photo took **646,574 bytes as PNG** and **78,768 bytes as JPEG at quality 75**. That is about **88% smaller than PNG** for this photo and setting. [See the benchmark](#8-benchmarks)

A typical photo JPEG converts RGB to **Y′CbCr**. **Y′** carries how light or dark the image looks. JPEG can store the color information at a lower resolution than the brightness information, which saves space.

Green is part of **Y′**. In the JPEG color convention used here, Y′ is calculated from red, green, and blue, with **green contributing the most**.

For example, **RGB `(40, 100, 160)` → Y′CbCr `(89, 168, 93)`** after rounding.

| Value | Number | What it represents |
| --- | ---: | --- |
| Y′ | 89 | Weighted mix of RGB. `0.299 × 40 + 0.587 × 100 + 0.114 × 160 = 88.9` before rounding. |
| Cb | 168 | Blue relative to Y′. `128 + (B − Y′) / 1.772 = 128 + (160 − 88.9) / 1.772 ≈ 168.12` before rounding. |
| Cr | 93 | Red relative to Y′. `128 + (R − Y′) / 1.402 = 128 + (40 − 88.9) / 1.402 ≈ 93.12` before rounding. |

**Cb** and **Cr** describe how much blue and red differ from Y′. When the decoder turns Y′CbCr back into RGB, it uses those three values to recover red and blue, then works out green from what remains in the Y′ calculation. That’s why there’s no separate green channel in Y′CbCr. [JFIF color conventions](https://www.itu.int/rec/T-REC-T.871)

### What does the quality number change?

Take an **8 × 8 grayscale block** with the same row repeated eight times. The middle of each row is slightly brighter than the edges. Here is one row before saving and after opening the JPEG:

```text
Original row      100  101  102  103  103  102  101  100
JPEG quality 75    99  100  102  103  103  102  100   99
JPEG quality 20   103  103  103  103  103  103  103  103
```

Quality 75 kept the bright middle, with small changes to the pixel values. At quality 20, the whole row came back as one shade. JPEG rounds numbers that describe patterns across the block. When the number describing a small change rounds to zero, that detail disappears. Lower quality usually means more of those details are rounded away and the file gets smaller. [JPEG specification](https://www.itu.int/rec/T-REC-T.81)

---

## 7. Image Coding on iOS

### How to load each format

An **asset catalog** (`.xcassets`) is where Xcode groups bundled artwork by name. An **Image Set** can hold variants for different screen scales or light and dark appearance. Load a compiled Image Set with `UIImage(named: "AssetName")`. For a loose bundled file, get its file URL with `Bundle.main.url(forResource:withExtension:)`. A downloaded file can go straight to the appropriate loader. [Apple, Adding images to your Xcode project](https://developer.apple.com/documentation/xcode/adding-images-to-your-xcode-project)

| Format | When support started | How to load it | Does it need an asset catalog? |
| --- | --- | --- | --- |
| JPEG | UIKit since the original iPhone SDK. Xcode 6 added JPEG Image Sets. | `UIImage(data: jpegBytes)` or `UIImage(named: "Photo")` for an Image Set. | Optional. A loose file or downloaded data works. |
| PNG | UIKit since the original iPhone SDK. | `UIImage(data: pngBytes)` or `UIImage(named: "Icon")` for an Image Set. | Optional. A loose file or downloaded data works. |
| WebP | Native Image I/O decoding from iOS 14. Safari 14 also added WebP. | Open the bytes with `CGImageSourceCreateWithData`, get a `CGImage` with `CGImageSourceCreateImageAtIndex`, then use `UIImage(cgImage:)`. | Bundle the file as a loose resource or load downloaded bytes. Xcode 27.2 rejected `.webp` in an Image Set in our compile check. |
| SVG | Xcode 12 added SVG Image Sets, with vector preservation on deployment targets of iOS 13 or later. | `UIImage(named: "Logo")` for an Image Set. A `WKWebView` can open a remote SVG with `webView.load(URLRequest(url: svgURL))`. | Use an Image Set for the named UIKit image. A web view can load the SVG directly. |
| PDF | Xcode 6 added PDF Image Sets. PDFKit and **Preserve Vector Data** for PDF Image Sets arrived with iOS 11 and Xcode 9. | `UIImage(named: "Badge")` for artwork. For a document, set `pdfView.document = PDFDocument(url: pdfURL)`. | Use an Image Set for named artwork. PDFKit opens the document directly. |

[Apple, UIImage](https://developer.apple.com/documentation/uikit/uiimage) · [Xcode 6 release notes](https://developer.apple.com/library/archive/documentation/Xcode/Conceptual/RN-Xcode-Archive/Chapters/xc6_release_notes.html) · [Xcode 12 release notes](https://developer.apple.com/documentation/xcode-release-notes/xcode-12-release-notes/) · [Apple, Updating Your App for iOS 11](https://developer.apple.com/videos/play/wwdc2017/204/) · [Apple, PDFView](https://developer.apple.com/documentation/pdfkit/pdfview) · [iOS 14 Image I/O WebP notes](https://github.com/SDWebImage/SDWebImage/releases/tag/5.9.0) · [Safari 14 release notes](https://developer.apple.com/documentation/safari-release-notes/safari-14-release-notes)

### How to read iPhone display specs

Take the **iPhone SE (3rd generation)** as an example. The dimensions below are written as width × height in portrait. [iPhone display resolutions and scale factors](https://iosref.com/res) · [Apple, iPhone SE tech specs](https://support.apple.com/en-us/111866)

| Column | What it means | iPhone SE example |
| --- | --- | --- |
| Device | The model these numbers describe | iPhone SE (3rd generation) |
| Diagonal size | The physical distance from one screen corner to the opposite corner | 4.7 inches |
| Logical resolution | The screen width and height in **points**, the units used for app layout | 375 × 667 pt |
| Scale factor | How many pixels iOS renders per point along each direction | 2×, or 2 pixels across and 2 pixels down per point |
| Actual resolution | The screen's physical pixel grid | 750 × 1,334 px. On this model, both point dimensions are doubled. |
| Aspect ratio | The shape of the screen, expressed as width relative to height | About 9:16 in portrait |
| PPI | **Pixels per inch**, or how many physical pixels fit along one inch of the screen | 326 pixels per inch |

Use **points** to lay out the app and **scale factor** to choose how many pixels an icon needs. **PPI** tells you how tightly the physical pixels are packed. On some models iOS resizes the rendered image to fit the physical panel, so the scale factor and actual resolution are useful as separate columns. [Apple, Images](https://developer.apple.com/design/human-interface-guidelines/images) · [iPhone resolution notes](https://iosref.com/res)

### Comparing iPhone screens

| iPhone | Screen diagonal | Logical size | Scale | Actual pixels | Portrait aspect ratio | PPI |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| iPhone 3GS | 3.5 in | 320 × 480 pt | 1× | 320 × 480 px | 2:3 | 163 |
| iPhone SE (3rd generation) | 4.7 in | 375 × 667 pt | 2× | 750 × 1,334 px | ≈ 9:16 | 326 |
| iPhone 11 | 6.1 in | 414 × 896 pt | 2× | 828 × 1,792 px | ≈ 9:19.5 | 326 |
| iPhone 16 Pro | 6.3 in | 402 × 874 pt | 3× | 1,206 × 2,622 px | ≈ 9:19.5 | 460 |

The iPhone SE and iPhone 11 both use **2×** and **326 PPI**. The iPhone 11 has a larger screen, so it has room for more points and more pixels. The iPhone 16 Pro uses **3×** even though its layout is narrower in points than the iPhone 11. [iOS Ref, iPhone resolutions](https://iosref.com/res#iphone)

### PNG at 1×, 2×, and 3×

The **iPhone SE (3rd generation)** has a **2×** display. The **iPhone 16 Pro** has a **3×** display. If you give a line a width of **10 points** in your app, the iPhone SE draws it **20 pixels** wide and the iPhone 16 Pro draws it **30 pixels** wide. The layout uses the same 10 points on both phones. [iPhone display resolutions and scale factors](https://iosref.com/res)

Export the same **24 × 24 pt** icon with more pixels for denser screens. The scale tells UIKit how many image pixels represent one point in each direction.

| Image Set slot | PNG dimensions | Intended size in the app |
| --- | ---: | ---: |
| 1× | 24 × 24 px | 24 × 24 pt |
| 2× | 48 × 48 px | 24 × 24 pt |
| 3× | 72 × 72 px | 24 × 24 pt |

Put the variants in the same Image Set and load them by one name, such as `UIImage(named: "Icon")`. UIKit can pick the variant that matches the display. [Apple, Adding images to your Xcode project](https://developer.apple.com/documentation/xcode/adding-images-to-your-xcode-project)

**Can we use just 3×?** Yes. If you load the 72 × 72 pixel PNG as a 3× image and display it at 24 × 24 pt, a 2× screen can draw it at 48 × 48 pixels. The 3× source has more pixels to decode than a matching 2× source. For bundled bitmap artwork, Apple recommends supplying 2× and 3× variants for iOS. [Apple, Images](https://developer.apple.com/design/human-interface-guidelines/images) · [Apple, UIImage.scale](https://developer.apple.com/documentation/uikit/uiimage/scale)

### Preserve Vector Data

Suppose Xcode treats an SVG as **24 × 24 pt** and **Preserve Vector Data** is off. Xcode turns the drawing into a bitmap. If the image fills a **48 × 48 pt** image view, UIKit stretches the existing pixels instead of redrawing the shape. That can soften its edges.

With **Preserve Vector Data** on, Xcode keeps the drawing instructions so UIKit can redraw the shape at the larger size. The SVG's `viewBox="0 0 24 24"` defines its internal coordinates. This example assumes the asset's intended size is 24 × 24 pt.

---

## 8. Benchmarks

We saved four images as PNG, JPEG, and WebP. Each image started at **768 × 512 pixels** with the same RGB values for every format tested.

![The four benchmark images: a photo, an icon, a gradient, and a mock app screenshot](Assets/benchmark-sources.png)

### How large is the file?

| Image | PNG | JPEG 20 | JPEG 75 | WebP 75 | Lossless WebP |
| --- | ---: | ---: | ---: | ---: | ---: |
| Photo | 646,574 | 27,519 | 78,768 | 60,450 | 410,142 |
| Icon | 12,118 | 4,999 | 8,872 | 3,326 | 6,002 |
| Gradient | 2,207 | 2,990 | 4,164 | 2,002 | 428 |
| Screenshot | 32,559 | 12,791 | 27,850 | 14,054 | 8,264 |

All sizes are in **bytes**. PNG and lossless WebP reproduced every original RGB value in all four images. The quality numbers are settings for each encoder. JPEG 75 and WebP 75 can produce different visual quality.

- **Photo.** WebP 75 was about **23% smaller** than JPEG 75 at the tested settings.
- **Gradient.** Lossless WebP was the smallest file in this row. It preserved the smooth changes in color in **428 bytes**.
- **Screenshot.** Lossless WebP used **8,264 bytes** and kept the text intact. The close-up below shows why text is worth checking when you use a lossy format. Fine color changes are easiest to spot around the letters.


### How much CPU does encoding and decoding take?

**Encoding** turns pixels into a file. **Decoding** opens the file and rebuilds the pixels. CPU time measures how long the process actually ran on the processor. Elapsed time measures how long the operation took from start to finish.

| Format | Encode CPU | Decode CPU | Encode elapsed | Decode elapsed |
| --- | ---: | ---: | ---: | ---: |
| PNG, optimized | 71.31 ms | 5.59 ms | 71.31 ms | 5.59 ms |
| JPEG 75 | 2.60 ms | 1.21 ms | 2.60 ms | 1.21 ms |
| WebP 75 | 69.19 ms | 4.39 ms | 69.19 ms | 4.39 ms |
| Lossless WebP | 351.12 ms | 7.04 ms | 351.17 ms | 7.04 ms |

JPEG took the least CPU time for this photo. WebP 75 produced the smaller file from the pair and took more CPU time to encode and decode it. If a server encodes the photo once, that cost is paid once. Every phone that opens the file still has to decode it.

Each figure is the median of 40 runs on the same Blue Marble photo, processed in memory on an Apple M5 Pro MacBook Pro. Both WebP runs used encoder method 6.
