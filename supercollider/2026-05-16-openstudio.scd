// do resonators in SC

// coil sine sweep
// mode seeking sweep?


(
s.options.sampleRate = 48000;
s.options.numInputBusChannels = 8;
s.options.numOutputBusChannels = 8;
s.options.hardwareBufferSize = 64;
s.options.blockSize = 64;
s.options.inDevice =  "K-Mix";
s.options.outDevice = "K-Mix";
s.options.numWireBufs = 512;
s.options.memSize = 8192*256;

MIDIClient.init;
MIDIIn.connectAll;
~grid_src = MIDIClient.sources.detect { |e| e.device.containsi("Grid") };
~grid_src.notNil.if{
	MIDIdef.cc(\controller, {
		arg val, num, chan, src;
		var set = { |n,k,v| Ndef(n).set(k.postln, v.postln) };
		// [\cc, val, num, chan].postln;
		switch(num)
		//pots
		{32}{set.(\coil, \knob_0, val/127)}
		{33}{set.(\coil, \knob_1, val/127)}
		{34}{set.(\coil, \knob_2, val/127)}
		{35}{set.(\coil, \knob_3, val/127)}
		//faders
		{36}{set.(\coil, \fader_0, val/127)}
		{37}{set.(\coil, \fader_1, val/127)}
		{38}{set.(\coil, \fader_2, val/127)}
		{39}{set.(\coil, \fader_3, val/127)}
	},chan:0,srcID:~grid_src.uid);
	/*MIDIdef.noteOn(\controllerbuttons, {
	arg val, num, chan, src;
	[\noteOn, val, num, chan].postln;
	switch(num)
	//buttons
	{40}{}
	{41}{}
	{42}{}
	{43}{}
	},chan:0);*/
};


s.waitForBoot{

	~record_bus = Bus.audio(s, 10);

	~synth_bus = Bus.audio(s, 2);

	// IIR crossover, Limiter on sub and PV_Compander on rest
	// Limiter delay is dur*2
	// IFFT needs to be scaled by 2*hop
	// FFT delay is fft_size - block_size
	~spectral_comp = {
		arg out;
		var	limit_level=\limit_level.kr(-24).dbamp; // base limit
		var slope=\slope.kr(0.2);
		var expand=\expand.kr(1);
		// var dry_level=\dry_level.kr(-45).dbamp;
		// var fft_size=1024;
		var fft_size=256;
		var hop=0.25;
		var lo=\lo.kr(100); // sub crossover
		var lo_adjust=\lo_adjust.kr(6).dbamp; //raise limit for sub
		var fs = [700,2700,5500,2000]; //band centers
		var gs = [6,-12,3,-6]; // raise limit for bands
		var qs = [2,1,0.5,2]; // rq for bands
		var filt = { |i| (i+1==fs.size).if{BHiShelf}{BPeakEQ}};
		var fft,lp,hp;
		// preemphasis
		fs.size.do{ |i| out = filt.(i).ar(out, fs[i], qs[i], 0-gs[i])};
		// IIR crossover
		lp = LPF.ar(LPF.ar(out,lo),lo);
		hp = HPF.ar(HPF.ar(out,lo),lo);
		// spectral compander
		fft = FFT(LocalBuf(fft_size!(out.isArray.if{out.size}{1})), hp, hop);
		fft = PV_Compander(
			fft, fft_size.sqrt*limit_level, expand, slope);
		hp = IFFT(fft)*2*hop;

		// sub limiter
		lp = Limiter.ar(lp, limit_level*lo_adjust,
			fft_size-BlockSize.ir*SampleDur.ir/2);

		out = lp + hp;
		fs.size.do{ |i| out = filt.(i).ar(out, fs[i], qs[i], gs[i])};

		out = LeakDC.ar(out);

		out
	};

	// ~softplus = {arg x; (1+x.exp).log};
	// ~swish = {arg x; (x-1.2785)/(1+(1.2785-x).exp + 0.27846)};
	Ndef(\coil, {
		var in = SoundIn.ar([0,1,2,3]);
		var filt = LPF.ar(HPF.ar(in,[400, 150, 200, 100]*2),8000);
		var f0 = ZeroCrossing.ar(filt);
		var knobs = [\knob_1,\knob_0,\knob_3,\knob_2].collect{arg k; k.kr(0, 3e-2)};
		// var out = SoundIn.ar([0,1]);
		// out = Mix(~spectral_comp.(out));
		// out = Limiter.ar(out*24.dbamp,dur:5e-2);
		// var f = Sweep.ar(Impulse.ar(0), 1pi/1000000/amp.pow(2)).sin +1 /2 **3 * 1000;
		// var amp = Amplitude.ar(in, 0.03, 0.03);
		// var amp = in.collect{ arg x; var h = Hilbert.ar(x); hypot(h[0], h[1])}.lag(1e-3)};
		var amp = in.collect{ arg x; var h = Hilbert.ar(x); (h*h).sum.lag2(3e-3).sqrt};
		// var d = Sanitize.ar(5e-7/HPZ1.ar(amp)).lag(1e-2);// up when amp increasing, down when decreasing, diverge when flat
		// var d = Sanitize.ar(10.pow(knobs*4-4)*amp/HPZ1.ar(amp)).lag(10.pow(knobs*(-4)));
		// var d = Sanitize.ar(10.pow(knobs*5)*HPZ1.ar(amp)/amp).lag(10.pow(knob0*(-5)));
		// var d = Sanitize.ar(10.pow(knobs*5-6)*f0/HPZ1.ar(f0)).lag(10.pow(knob0*(-5)));
		var d = Sanitize.ar(10.pow(knobs*5-6)*amp/HPZ1.ar(amp));//.lag(1e-3);
		// var d = 10.pow(knobs*4-7)/(HPZ1.ar(amp)+1e-7).lag(1e-2);// wrong but best one so far
		// var d = Sanitize.ar(10.pow(knobs*4-7)/HPZ1.ar(amp)).lag(3e-3);
		// var d = 1e-4*~swish.(-1e8*HPZ1.ar((amp+1e-8).log));// speed up when amp decreasing, stop when flat, slow when increasing
		// var sw = Sweep.ar(Impulse.ar(0), 1pi*d).sin +1 /2;
		var sw = Sweep.ar(Impulse.ar(0), 1pi*d).fold2 +1 /2;
		// var sw = Phasor.ar(1, d*SampleDur.ir);

		var f = sw**4 * (16000*knobs.pow(3)+500) + [963/2, 213*2, 228*2, 116*2];


		// var out = SinOsc.ar(f)*\fader_0.kr(0, 3e-2).pow(3);
		var fd = [\fader_1,\fader_0,\fader_3,\fader_2].collect{arg k; k.kr(0, 3e-2)};
		// var out = SinOsc.ar(f);
		var out = SinOsc.ar(f) * (amp*30.dbamp).distort;
		// out = out/2 + (~spectral_comp.(in*36.dbamp)/4) + (Limiter.ar(in*36.dbamp)/16);
		// var out = (
			// SinOsc.ar(f, mul:knobs.sqrt*0.7) +
			// Limiter.ar(filt*36.dbamp, 0.2, 3e-3) +
			// (~spectral_comp.(filt*36.dbamp)*0.3) +
			// SinOsc.ar(f0.lag2(1-knobs), mul:knobs*0.4) +
		// 0);
		out = LPF.ar(out*fd, fd.pow(4)*16000);
		// d.poll;
		// knobs.poll;
		// f.poll;
		// f0.poll;
		// amp.poll;
		// amp.scope;
		// HPZ1.ar((amp+1e-8).log).scope;
		Out.ar(2, out*[1,1,1,1]);
	});


	// Ndef(\input, {
	// 	var in = SoundIn.ar([0,1]);
	// 	var param = \param.kr(0,0.02);
	// 	Out.ar(~record_bus.index+8, in);
	// 	in = BLowPass4.ar(in, (1-param.pow(3))*20000+20);
	// 	in = HPF.ar(in, 50);
	// 	in = FreqShift.ar(in, -0.5);
	// 	in;
	// });

}
)

Recorder(s).record("/Users/victor/Music/SuperCollider Recordings/cnn.wav", ~record_bus.index, ~record_bus.numChannels);