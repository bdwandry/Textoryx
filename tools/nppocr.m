// nppocr.m — read the text out of a window capture.
//
// A screenshot-diff harness has to answer "does this window say the same thing",
// and there are only two ways to know: a person looks at the picture, or the
// harness reads it. Looking does not scale past one screen and it cannot run in a
// QA script at all, so this is the second way: Vision's text recognizer over a
// capture, with each string's bounding box in the same top-left point space the
// captures are measured in (see tools/nppshot.py).
//
// It is also how a delta gets adjudicated instead of argued. "The port's band at
// 37pt looks like text" is not a finding; "it reads 'File Edit Search View ...'
// at x=16..268pt" is, and it is the kind of line that belongs in the phase log.
//
// Output, one recognized line per row:
//
//     <x> <y> <w> <h>\t<confidence>\t<text>
//
// Usage:
//     nppocr <png>                       whole image
//     nppocr <png> <x> <y> <w> <h>       a crop, in DEVICE pixels
//
// Compile:
//     clang -fobjc-arc -framework Vision -framework AppKit -framework CoreImage \
//           -o tools/nppocr tools/nppocr.m
//
// (CoreImage is not decoration: CIImage lives there, not in AppKit, and the link
// fails with one undefined symbol if it is missing.)

#import <AppKit/AppKit.h>
#import <CoreImage/CoreImage.h>
#import <Foundation/Foundation.h>
#import <Vision/Vision.h>

int main(int argc, const char *argv[])
{
	@autoreleasepool
	{
		if (argc < 2)
		{
			fprintf(stderr, "usage: nppocr <png> [x y w h]\n");
			return 2;
		}
		NSImage *img = [[NSImage alloc] initWithContentsOfFile:@(argv[1])];
		if (!img)
		{
			fprintf(stderr, "nppocr: cannot read %s\n", argv[1]);
			return 2;
		}
		CGImageRef cg = [img CGImageForProposedRect:NULL context:NULL hints:NULL];
		if (!cg)
		{
			fprintf(stderr, "nppocr: no CGImage in %s\n", argv[1]);
			return 2;
		}

		// The crop is in device px, because that is what a capture is measured in;
		// Vision's request rect is a unit rect in bottom-left space, so the flip lives
		// here rather than in every caller.
		CGRect crop = CGRectMake(0, 0, CGImageGetWidth(cg), CGImageGetHeight(cg));
		if (argc >= 6)
		{
			crop = CGRectMake(atof(argv[2]), atof(argv[3]), atof(argv[4]), atof(argv[5]));
			if (crop.origin.x + crop.size.width > CGImageGetWidth(cg)
			    || crop.origin.y + crop.size.height > CGImageGetHeight(cg))
			{
				fprintf(stderr, "nppocr: crop %gx%g+%g+%g is outside the %zux%zu image\n",
				        crop.size.width, crop.size.height, crop.origin.x, crop.origin.y,
				        CGImageGetWidth(cg), CGImageGetHeight(cg));
				return 2;
			}
		}
		CGImageRef sub = CGImageCreateWithImageInRect(cg, crop);

		VNRecognizeTextRequest *req = [[VNRecognizeTextRequest alloc] init];
		req.recognitionLevel = VNRequestTextRecognitionLevelAccurate;
		req.recognitionLanguages = @[ @"en-US" ];
		req.usesLanguageCorrection = YES;
		// The whole point is small UI text — 11 pt menu labels and 9 pt status-bar
		// segments — and Vision's default minimum rejects exactly that.
		req.minimumTextHeight = 0.005;

		CIImage *ci = [CIImage imageWithCGImage:sub];
		VNImageRequestHandler *handler = [[VNImageRequestHandler alloc]
		    initWithCIImage:ci options:@{}];
		NSError *err = nil;
		if (![handler performRequests:@[ req ] error:&err])
		{
			fprintf(stderr, "nppocr: %s\n", err.localizedDescription.UTF8String);
			return 2;
		}

		for (VNRecognizedTextObservation *o in req.results)
		{
			VNRecognizedText *t = [[o topCandidates:1] firstObject];
			if (!t)
				continue;
			// Vision's box is normalized to the cropped image, origin bottom-left.
			const CGRect b = [o boundingBox];
			const double x = b.origin.x * crop.size.width + crop.origin.x;
			const double y = (1.0 - (b.origin.y + b.size.height)) * crop.size.height
			             + crop.origin.y;
			printf("%.0f %.0f %.0f %.0f\t%.2f\t%s\n", x, y, b.size.width * crop.size.width,
			       b.size.height * crop.size.height, t.confidence, t.string.UTF8String);
		}
		CGImageRelease(sub);
	}
	return 0;
}
