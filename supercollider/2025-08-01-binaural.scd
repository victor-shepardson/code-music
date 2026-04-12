(
s.options.inDevice = "BlackHole 16ch";
s.options.numInputBusChannels = 0;
s.options.outDevice = "AirPods Pro - Find My 2";
s.options.blockSize = 32;
s.boot;
)

(
{

	// var r = 7.83*4;
	// var r = 7.83*2;
	// var r = 7.83;
	// var r = 7.5;
	// var r = 5;
	var r = (SinOsc.ar(1/600)/2*3+4);
	// var r = 5*2.pow(SinOsc.ar(1/600)/2);
	// var r = 3;
	// var h = SinOsc.ar(r*32, [0, 0.5pi], mul:2.pow(1+SinOsc.ar(r/128))).sin;
	var x = SinOsc.ar(r*32, mul:2.pow(1+SinOsc.ar(r/128))).sin;
		// var x = PinkNoise.ar;
	// var x = WhiteNoise.ar;
	// var x = GrayNoise.ar;
	// var x = ClipNoise.ar;
	// var h = HilbertFIR.ar(x, LocalBuf(2048, 2));
	var h = Hilbert.ar(x);
	// var m = Hilbert.ar(GrayNoise.ar);
	// var m = Hilbert.ar(ClipNoise.ar);
	// var m = HilbertFIR.ar(GrayNoise.ar, LocalBuf(2048, 2));
	// var m = SinOsc.ar(r*8*2.pow(SinOsc.ar(r)/2), [0, 0.5pi], mul:2.pow(1+SinOsc.ar(r/128/3))).sin;
	var m = Hilbert.ar(SinOsc.ar(r*8*2.pow(SinOsc.ar(r)/2), mul:2.pow(1+SinOsc.ar(r/128/3))).sin);
	var mx = m*h;
	var lr = mx[1]*[-1, 1]+mx[0];
	lr * (-12).dbamp;
}
.play;
)