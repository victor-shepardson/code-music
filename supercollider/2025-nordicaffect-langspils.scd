(
s.options.numInputBusChannels = 8;
s.options.numOutputBusChannels = 8;
s.options.hardwareBufferSize = 128;
// s.options.inDevice = "16A";
// s.options.outDevice = "16A";
s.options.numWireBufs = 2048;
s.options.memSize = 8192*32;
s.options.sampleRate = 48000;

s.options.inDevice = "K-Mix";
s.options.outDevice = "K-Mix";
// s.options.inDevice = "UMC404HD 192k";
// s.options.outDevice = "UMC404HD 192k";
// s.options.inDevice = "BlackHole 16ch";
// s.options.outDevice = "BlackHole 16ch";
// s.options.inDevice = "Macbook Pro Microphone";
// s.options.outDevice = "Macbook Pro Speakers";
// s.options.outDevice = "External Headphones";

"OMP_NUM_THREADS".setenv("1");

s.waitForBoot{

	/*~dir = "/Users/victor/Library/CloudStorage/OneDrive-Menntaský/IIL (main archive)/Research Data/2024/2024_10_ halla_hauntograms/Datasets/Halla Lovisa/individual";
	~samples = [
		"speaks-001.wav",
		//
		].collect{ |samp| Buffer.read(s, ~dir+/+samp)};*/

	~ins = [0, 1]; // input channels for violin, cello

	~dry_bus = Bus.audio(s, 3); // sampler, violin, cello
	~mix_bus = Bus.audio(s, 13); // sampler, quad violin fx, quad cello fx, quad feedback
	~rec_bus = Bus.audio(s, 16); // + dry

	SynthDef(\synth, { |f0|
		var env = EnvGen.kr(
			Env.perc(releaseTime:1.3), \gate.kr(1), doneAction: Done.freeSelf
		);
		var sound = Saw.ar(f0*2.pow(SinOsc.ar(3*env+3, mul:1/128)+(env/32)))*0.2;
		sound = BMoog.ar(sound, (f0*2.pow(env*5+3)).clip(20,22000));
		sound = sound * env;
		Out.ar(~dry_bus, sound);
		// sound = Limiter.ar(\drive.kr(2.5)*sound);
		// Out.ar(~mix_bus, Pan2.ar(sound, \pan.kr(0)));
		Out.ar(~mix_bus, sound);
	}).add;
	// SynthDef(\sample, { |buf, delay=0|
	// 	var sound = PlayBuf.ar(
	// 		1, buf, BufRateScale.kr(buf), doneAction: Done.freeSelf
	// 	);
	// 	sound = sound * EnvGen.kr(
	// 		Env.asr(releaseTime:0.3), \gate.kr(1), doneAction: Done.freeSelf
	// 	);
	// 	Out.ar(~dry_bus, sound);
	// 	// sound = Limiter.ar(\drive.kr(2.5)*sound);
	// 	sound = DelayN.ar(sound, 0.5, delay);
	// 	// Out.ar(~mix_bus, Pan2.ar(sound, \pan.kr(0)));
	// 	Out.ar(~mix_bus, sound);
	// }).add;

	Ndef(\inputs, {
		var sound = SoundIn.ar(~ins);
		Out.ar(~dry_bus.index+1, sound);
	});

	// ~mix_bus.scope

	Ndef(\mixer, {
		var stereo, quad;
		var fader_dry = \fader_dry.kr(0).clip(0,1).lag(0.1);
		var fader_violin = \fader_violin.kr(0).clip(0,1).lag(0.1);
		var fader_cello = \fader_cello.kr(0).clip(0,1).lag(0.1);
		var fader_feedback = \fader_feedback.kr(0).clip(0,1).lag(0.1);

		var f1 = \f1.kr(500);
		var f2 = \f2.kr(2000);
		var f3 = \f3.kr(700);
		var f4 = \f4.kr(1000);

		var in = In.ar(~mix_bus.index, ~mix_bus.numChannels);

		var dry = LPF.ar(HPF.ar(in[0],
			(1-fader_dry)*f1+20), fader_dry.pow(2)*20000+f1
		) * fader_dry;
		var violin = LPF.ar(HPF.ar(in[1..4],
			(1-fader_violin)*f2+20), fader_violin.pow(2)*20000+f2
		) * fader_violin;
		var cello = LPF.ar(HPF.ar(in[5..8],
			(1-fader_cello)*f3+20), fader_cello.pow(2)*20000+f3
		) * fader_cello;
		var feedback = LPF.ar(HPF.ar(in[9..12],
			(1-fader_feedback)*f4+20), fader_feedback.pow(2)*20000+f4
		) * fader_feedback;

		Out.ar(~rec_bus.index, Limiter.ar(In.ar(~dry_bus.index, ~dry_bus.numChannels)++violin++cello++feedback));

		// dry = Pan2.ar(dry);
		dry = dry!4 / 2;
		quad = dry + violin + cello + feedback;
		stereo = Splay.ar(quad);
		Limiter.ar(stereo ++ quad)
	}).play;

	MIDIIn.connectAll;

	// t = Date.localtime.rawSeconds;
	// ~loc = 0!16;
	v = IdentityDictionary();
	MIDIdef.cc(\encoders, {
		arg val, num, chan, src;
		var key = [\cc, num, chan].asSymbol;
		var lastval = v[key];
		var cw = ((val==127) && (lastval==127) || (val > (lastval?0))); // true if clockwise
		var inc = cw.if{1}{-1}*0.03;
		var set = { |y,k,v| [y,k,v].postln; Ndef(y).set(k, v) };
		v.put(key, val);
		// [\cc, val, num, chan].postln;
		switch(num)
		//encoders(first column)
		{32}{}
		{36}{}
		{40}{}
		{44}{}
		//encoders (second column)
		{33}{}
		{37}{}
		{41}{}
		{45}{}
		//encoders (third column)
		{34}{}/*{~loc = ~loowi*inc + ~loc}*/
		{38}{}
		{42}{}
		{46}{}
		//encoders (fourth column)
		{35}{set.(\feedback, \plonks, val/127)}
		{39}{set.(\feedback, \squelch, val/127)}
		{43}{set.(\feedback, \plucks, val/127)}
		{47}{set.(\feedback, \drone, val/127)};
		// Ndef(\synth).set(\loc, ~loc.postln);
	},chan:0);
	MIDIdef.noteOn(\buttons, {
		arg val, num, chan, src;
		var sampler = { arg i; (val>0).if{
			~voice!?(_.release);
			~voice = Synth(\sample, [\buf, ~samples[i], \delay, (2048*2)/48000])
		}};
		var set = { |y,k,v| [y,k,v].postln; Ndef(y).set(k, v) };
		// [\noteOn, val, num, chan].postln;
		switch(num)
		//encoder buttons (first column)
		// {32}{sampler.(6)}
		// {36}{sampler.(5)}
		// {40}{sampler.(4)}
		// {44}{sampler.(3)}
		//encoder buttons (fourth column)
		{35}{}//{~loc = 0!16; Ndef(\synth).set(\loc, ~loc.postln)}
		{35}{set.(\feedback, \plonks, 0)}
		{39}{set.(\feedback, \squelch, 0)}
		{43}{set.(\feedback, \plucks, 0)}
		{47}{set.(\feedback, \drone, 0)}
	},chan:0);
	MIDIdef.cc(\controller, {
		arg val, num, chan, src;
		var set = { |y,k,v| [y,k,v].postln; Ndef(y).set(k, v) };
		// [\cc, val, num, chan].postln;
		switch(num)
		//pots
		{32}{/*set.(\synth, \knob, val/127)*/}
		{33}{set.(\violin, \knob, val/127)}
		{34}{set.(\cello, \knob, val/127)}
		{35}{set.(\feedback, \knob, val/127)}
		//faders
		{36}{set.(\mixer, \fader_dry, val/127)}
		{37}{set.(\mixer, \fader_violin, val/127)}
		{38}{set.(\mixer, \fader_cello, val/127)}
		{39}{set.(\mixer, \fader_feedback, val/127)}
	},chan:12);
	MIDIdef.noteOn(\controllerbuttons, {
		arg val, num, chan, src;
		var sampler = { arg i; (val>0).if{
			~voice!?(_.release);
			~voice = Synth(\sample, [\buf, ~samples[i], \delay, (2048*2)/48000])
		}};
		var synth = { arg f0; (val>0).if{
			~voice!?(_.release);
			~voice = Synth(\synth, [\f0, f0])
		}};
		// [\noteOn, val, num, chan].postln;
		switch(num)
		//buttons
		{40}{synth.(415/3)}
		{41}{synth.(415/2)}
		{42}{synth.(415*2/3)}
		// {40}{sampler.(0)}
		// {41}{sampler.(1)}
		// {42}{sampler.(2)}
		{43}{~voice!?(_.release);}
	},chan:12);
	// NdefMixer(s);
	~rec1 = Recorder(s);
	// ~rec2 = Recorder(s);
};
)

~voice = Synth(\sample, [\buf, ~samples[0]]); //
~voice.release(0.3)

~rec1.record(bus:~rec_bus.index, numChannels:~rec_bus.numChannels);
// ~rec2.record(bus:s.options.numOutputBusChannels+2, numChannels:5);

// (
~rec1.stopRecording;
// ~rec2.stopRecording;
// )

(
~pitchdown = {
	arg in, rates;
	var bdur = 64*SampleDur.ir;
	var ramp = bdur;
	var maxt = 10;
	//detect onsets
	var chain = FFT(LocalBuf(256), in);
    var ons = Onsets.kr(chain, 0.3, \complex);
	// delay line jumps to present on onset
	var tgl = ToggleFF.kr(ons);
	var route = [tgl, 1-tgl];
	var dt = Sweep.ar(ons*route);
	var env = Slew.ar(K2A.ar(route), 1/ramp, 1/ramp);//.lag(0.001);
	var decay = Slew.ar(K2A.ar(1-route), SampleRate.ir, 1/maxt);
	rates.collect{ |r| DelayC.ar(in, maxt, dt*(1-r) + bdur)*env*decay}.flatten;
	// var del = Mix(rates.collect{ |r| DelayC.ar(in, maxt, dt*(1-r) + bdur)})*env*decay;
	// del.sum!2
};
~pitchup = {
	arg in, rates;
	var bdur = 64*SampleDur.ir;
	var ramp = bdur;
	var maxt = 10;
	//detect onsets
	var chain = FFT(LocalBuf(256), in);
    var ons = Onsets.kr(chain, 0.3, \complex, mingap:100);
	// var lastons = Latch.kr(Delay1.kr(ons), ons);
	var tgl = ToggleFF.kr(ons);
	var route = [tgl, 1-tgl];
	var dts = Sweep.ar(ons*route); // time since last two onsets
	var del = rates.collect{ |r|
		var dt =  Phasor.ar(ons, SampleDur.ir*(1-r), dts[0], dts[1], dts[0]);
		var phase = Sanitize.ar(dt - dts[0] / (dts[1]-dts[0]));
		var ramp = 1 - (phase * 2 - 1).abs;
		ramp = (ramp*100).clip(0,1);
		DelayC.ar(in, maxt, dt)*ramp;
	};
	var env = Amplitude.ar(in) / (Amplitude.ar(del)+1e-2);//Slew.ar(K2A.ar(route), 1/ramp, 1/ramp);//.lag(0.001);
	del * env;
};

Ndef(\violin, {
	//violin
	var fx;
	var sound = In.ar(~dry_bus.index+1);
	var knob = \knob.kr(0, 0.02);
	fx = ~pitchup.(sound, [2,1.997,4,4.001]);
	// fx = ~pitchdown.(sound, [0.9995,0.998,0.996,0.993]);
	// fx = ~pitchdown.(sound, [0.5,0.497,0.997,0.25]);
	// fx = ~pitchdown.(sound, [0.5,0.25,0.125]);
	//
	SplayAz.ar(4, fx);

}).fadeTime_(1).play(
	~mix_bus.index+1, 4,
	nil,false,nil,nil,\addToHead
);

Ndef(\cello, {
	//cello
	var fx;
	var sound = In.ar(~dry_bus.index+2);
	var knob = \knob.kr(0, 0.02);
	// fx = ~pitchdown.(sound, [0.5,0.497]);
	fx = ~pitchdown.(sound, [0.5,0.997,0.497,0.25]);
	// fx = ~pitchdown.(sound, [0.5,0.25,0.125]);
	//
	SplayAz.ar(4, fx);

}).fadeTime_(1).play(
	~mix_bus.index+1+4, 4,
	nil,false,nil,nil,\addToHead
);


~getpitch = {
	arg x, l=0;
	// DC.ar(777);
	ZeroCrossing.ar(Integrator.ar(x, 0.99)).lag(5e-3);
	// (Integrator.ar(ZeroCrossing.ar(x), 0.75)%5000).lag(1e-3); //crazy style
	// K2A.ar(Median.kr(3, FluidPitch.kr(x, [\pitch], algorithm:0, windowSize:512, fftSize:1024, hopSize:64))).lag(l)
};
~normpitch = {
	arg x, f1;
	var f0 = ~getpitch.(x);
	x = FreqShift.ar(x, f1-f0);
};

~sincextremum = { |n|
    var q = n+0.5*pi;
    q - (1/q) - (q**(-3)*2/3)
};

~sinc = { |phi| var zero = (phi.abs<1e-8); phi.sin+zero/(phi+zero)};
~sincosc = { |freq, band=1, mul=1, add=0, cutoff=24000|
    var phi = LFSaw.ar(freq, iphase:0),
    band_ = band.min(cutoff/freq).max(1).floor,
	scale = ~sincextremum.(band_);
    ~sinc.(phi*scale)*mul*EnvGate.new+add
};
~sincosci = { |freq, band=1, mul=1, add=0, cutoff=24000, pm=0|
    var phi = LFSaw.ar(freq, iphase:0),
    band_ = band.min((cutoff/freq).floor).max(1),
    m = band_%1,
	scale0 = ~sincextremum.(band_.floor),
    scale1 = ~sincextremum.(band_.ceil);
    m*~sinc.(phi*scale1+pm)+(1-m*~sinc.(phi*scale0+pm))*mul*EnvGate.new+add
};
Ndef(\feedback, {

	var y;
	var x = In.ar(~dry_bus.index);
	var gate;

	var xp = ~getpitch.(x);

	var fb = Ndef.ar(\feedback, 4);

	// linear feedback
	var y_ = Sanitize.ar(fb[0..3]);

	// ?
	// var ff = \ff.kr(2, 0.05);

	// DC-coerced (?) feedback
	var flag = 0;
	var y__ = FreqShift.ar(y_, 0-~getpitch.(y_,flag));

	var idx = \knob.kr(0, 0.03).pow(3);


	// dry input ducking gain
	gate = (0-(Amplitude.ar(
		x, attackTime:0.03, releaseTime:0.1
	).ampdb+50)).dbamp.clip(0,1);
	// gate.poll;
	y = 0;

	// unruly drone
	// y = y + Blip.ar(415/4*[1/2,1,4/3,2] + (idx*1000*y__.rotate(1)), 100*y__.rotate(-1))*0.1; //monday
	y = y + (\drone.kr(0,0.03).pow(3) * 0.1 *
		~sincosci.(415/4*[1,4/3,2/3,1/2] + (idx*1000*y__.rotate(1).lag(10e-3)), [20,30,40,50]*idx*2.pow(y__.rotate(-1)))
	); //tuesday

	// plucks
	y = y + (\plucks.kr(0,0.03).pow(3) * [1,1/2,1,1] *
	BMoog.ar(
		Limiter.ar(CombC.ar(
			Dust.ar(4*idx.pow(0.25)!4),
			1,1/(415/2*[1,4/3,1/4,2/3]*(2.pow(y__.rotate(1)*4*idx))).lag(0.03),
			2.pow(y_.rotate(-1)*30*idx)*(8-(idx*3)))
	), idx*500+[500,2000,1500,1000]));

	// bouncy squelchy
	y = y + (\squelch.kr(0,0.03).pow(3) *
		Limiter.ar(CombC.ar(
			Blip.ar([11.5,7.333,9,13.25]/4*2.pow(y_.rotate(1)*4*idx), 200*2*2.pow(y__).rotate(-1)),
			1,1/(415/4*[1,4/3,1/4,2/3]*(2.pow(y__/4)*(idx+0.001))).lag(0.03), 1)));

	// plonks
	y = y + (\plonks.kr(0,0.03).pow(3) * 0.2 *
		Limiter.ar(Formlet.ar(
			Blip.ar([0.99,0.51, 0.7495, 0.663]*2.pow(y_.rotate(1)*8)*(y__.rotate(-1)*idx+1), 4000),
			(415*[1,4/3,1/2,2/3]+(y_*8000*idx)).clip(11, 20000).lag(0.03), 0.05, 0.3
	)));

	// evil
	// y = y + (0.03*(idx+0.25)*CombC.ar(
	// 	Saw.ar([11.25,11.333,11,11.5]*2.pow(y__/4)*(0.02+idx)),
	// 1, 1/(415*[1,1/2,4/3,2/3]+(2.pow(y__.rotate(1))*8000*idx)).clip(1, 20000).lag(2.pow(2*y__.rotate(1))), y__)).sin;

	// y3 = (CombC.ar(
	// 	SinOsc.ar([1.5,1.51]*2.pow(y2_*1), 4000),
	// 1, 1/([777/(1+ff),777*(1+ff)]+(y1__*8000*idx3)).clip(11, 20000).lag(0.03), -0.3)).sin;

	// y1 = BMoog.ar(
	// 	HPF.ar(Blip.ar(y2_*[7,8],1000)+FreqShift.ar(y1_, y1_*8000*idx1), 30),
	// 	500*2.pow(y1_)
	// ).softclip;

	// y = ~normpitch.(y, xp[1..2]);

	Limiter.ar(Sanitize.ar(y));//* gate;
}).fadeTime_(0.05).play(
	~mix_bus.index+1+8, 4,
	nil,false,nil,nil,\addToHead

);
)

~voice!?(_.release);
// {WhiteNoise.ar!2}.play



//kmix: violin + cello fingertip, reverb to orange

// intro (no electronics) -> drone under noodling

// icelandic tune (Ný upp rann þín sumarsól) -- with drone arc

// icelandic tune (hanni krummi) -- no electronics

// bugworld (switch to plucks)

// scottish tune -- plucks + violin processing

// 3 techniques -> experimental jam (drone + plonks -> processing, drone + squelch)

