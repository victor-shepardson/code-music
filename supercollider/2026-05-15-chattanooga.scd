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
		{33}{set.(\half, \thresh, val/127)}
		{34}{set.(\double, \thresh, val/127)}
		{35}{set.(\input, \param, val/127)}
		//faders
		{36}{set.(\coil, \fader_0, val/127)}
		{37}{set.(\mixer, \fader_1, val/127)}
		{38}{set.(\mixer, \fader_2, val/127)}
		{39}{set.(\mixer, \fader_3, val/127)}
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
	~swish = {arg x; (x-1.2785)/(1+(1.2785-x).exp + 0.27846)};
	Ndef(\coil, {
		var in = SoundIn.ar([0,1]);
		// var f0 = ZeroCrossing.ar(in).pow(0.25);
		var knob0 = \knob_0.kr(0, 3e-2);
		// var out = SoundIn.ar([0,1]);
		// out = Mix(~spectral_comp.(out));
		// out = Limiter.ar(out*24.dbamp,dur:5e-2);
		// var f = Sweep.ar(Impulse.ar(0), 1pi/1000000/amp.pow(2)).sin +1 /2 **3 * 1000;
		// var amp = Amplitude.ar(in, 0.03, 0.03);
		// var amp = in.collect{ arg x; var h = Hilbert.ar(x); hypot(h[0], h[1])}.lag(1e-3)};
		var amp = in.collect{ arg x; var h = Hilbert.ar(x); h.pow(2).sum.lag(3e-3).sqrt};
		// var d = Sanitize.ar(5e-7/HPZ1.ar(amp)).lag(1e-2);// up when amp increasing, down when decreasing, diverge when flat
		var d = Sanitize.ar(10.pow(knob0*5-4)*amp/HPZ1.ar(amp)).lag(10.pow(knob0*(-5)));
		// var d = Sanitize.ar(10.pow(knob0*5)*HPZ1.ar(amp)/amp).lag(10.pow(knob0*(-5)));
		// var d = Sanitize.ar(10.pow(knob0*5-6)*f0/HPZ1.ar(f0)).lag(10.pow(knob0*(-5)));
		// var d = Sanitize.ar(10.pow(knob0*5-4)*amp/HPZ1.ar(amp));//.lag(1e-3);
		// var d = 1e-7/(HPZ1.ar(amp)+1e-7).lag(1e-2);// wrong but best one so far
		// var d = 1e-4*~swish.(-1e8*HPZ1.ar((amp+1e-8).log));// speed up when amp decreasing, stop when flat, slow when increasing
		var f = Sweep.ar(Impulse.ar(0), 1pi*d).sin +1 /2 **4 * 2000 + 100;

		// var f = 2.pow(Phasor.ar(1, d*SampleDur.ir) *7 +6);

		// var out = SinOsc.ar(f)*\fader_0.kr(0, 3e-2).pow(3);
		var fd = \fader_0.kr(0, 3e-2);
		var out = SinOsc.ar(f);
		// out = out/2 + (~spectral_comp.(in*36.dbamp)/4) + (Limiter.ar(in*36.dbamp)/16);
		out = out/2 + (Limiter.ar(in*36.dbamp)/10);
		out = LPF.ar(out*fd, fd.pow(4)*16000);
		// d.poll;
		// f.poll;
		// f0.poll;
		// amp.poll;
		// HPZ1.ar((amp+1e-8).log).scope;
		Out.ar(0, out*[1,1]);
	});

	Ndef(\mixer, {
		var in0 = Splay.ar(In.ar(~synth_bus.index,~synth_bus.numChannels)); // stereo
		var in1 = \in_1.ar(0!2); //stereo
		var in2 = \in_2.ar(0!2); //stereo
		var in3 = \in_3.ar(0!2); //stereo
		var fd0 = \fader_0.kr(0, 3e-2);
		var fd1 = \fader_1.kr(0, 3e-2);
		var fd2 = \fader_2.kr(0, 3e-2);
		var fd3 = \fader_3.kr(0, 3e-2);
		var line0 = (in0*fd0.pow(3));
		var line1 = (in1*fd1.pow(3));
		var line2 = (in2*fd2.pow(3));
		var line3 = (HPF.ar(LPF.ar(in3,fd3.pow(3)*16000), 1-fd3 * 100)*fd3);
		var sig = (line0+line1+line2+line3) * 36.dbamp;
		sig = Sanitize.ar(sig);
		sig = HPF.ar(sig, 30);
		// sig = Limiter.ar(sig);
		sig = ~spectral_comp.(sig);
		Out.ar(2, sig);
		Out.ar(~record_bus.index, line0);
		Out.ar(~record_bus.index+2, line1);
		Out.ar(~record_bus.index+4, line2);
		Out.ar(~record_bus.index+6, line3);
	});

	/*~half_rates = [0.499,0.501];
	// ~half_rates = [0.499,0.501,0.251,0.249];
	// ~half_rates = [0.5,0.25,0.125,0.0625];
	Ndef(\half, {
		var bdur = BlockSize.ir*SampleDur.ir;
		var ramp = bdur;
		var maxt = 20;
		// var in = DelayC.ar(Limiter.ar(HPF.ar(Mix(\in.ar(0!2)), 200)), 10, 1);
		var ins = \in.ar(0!2);
		Splay.ar(ins.collect{ arg in;
			// var in = DelayC.ar(Limiter.ar(HPF.ar(SoundIn.ar([0]), 200)), 10, 1);
			//detect onsets
			var chain = FFT(LocalBuf(256), in);
			var ons = Onsets.kr(chain, \thresh.kr(0.3, 0), \complex);
			// delay line jumps to present on onset
			var tgl = ToggleFF.kr(ons);
			var route = [tgl, 1-tgl];
			var dt = Sweep.ar(ons*route);
			var env = Slew.ar(K2A.ar(route), 1/ramp, 1/ramp);//.lag(0.001);
			var decay = Slew.ar(K2A.ar(1-route), SampleRate.ir, 1/maxt);
			var del = ~half_rates.collect{ |r| Mix(DelayC.ar(in, maxt, dt*(1-r) + bdur)*env*decay)};
			// del = Splay.ar(del);
			del;//Mix(del)!2;
		}.flatten.scramble);
	});*/


	// ~half_rates = [0.499,0.501,0.251,0.249,0.126,0.124];
	~half_rates = [0.251,0.249,0.126,0.124];
	Ndef(\half, {
		var ins = \in.ar(0!2);
		var param = \thresh.kr(0,0);
		Splay.ar(ins.collect{ arg in;
			var f0 = ZeroCrossing.ar(Integrator.ar(in, 0.99)).lag2(1e-2);
			// f0.poll;
			FreqShift.ar(in, ((f0 * ~half_rates)-f0));
		}.flatten.scramble);
	});


	// ~double_rates = [1.99,2.01];
	~double_rates = [0.495, 0.505, 0.995, 1.005, 1.995, 2.005];
	// ~double_rates = [0.5, 1, 2];
	// ~double_rates = [2,4,8];
	// ~double_rates = [2,3,4,5,6,7,8];
	// ~double_rates = 1/[2,3,4,5,6,7,8,9]*8+1;
	Ndef(\double, {
		var bdur = BlockSize.ir*SampleDur.ir;
		var ramp = bdur;
		var maxt = 20;
		var ins = \in.ar(0!2);
		// var in = DelayC.ar(Limiter.ar(6.dbamp*HPF.ar(LPF.ar(SoundIn.ar([0]), 10000), 50)), 10, 0.5);
		//detect onsets
		Mix(ins.collect{ arg in;
			var chain = FFT(LocalBuf(256), in);
			var ons = Onsets.kr(chain, \thresh.kr(0.3, 0), \complex, mingap:100);
			// var lastons = Latch.kr(Delay1.kr(ons), ons);
			var tgl = ToggleFF.kr(ons);
			var route = [tgl, 1-tgl];
			var dts = Sweep.ar(ons*route); // time since last two onsets
			var del = ~double_rates.collect{ |r|
				var dt =  Phasor.ar(ons, SampleDur.ir*(1-r), dts[0], dts[1], dts[0]);
				var phase = Sanitize.ar(dt - dts[0] / (dts[1]-dts[0]));
				var ramp = 1 - (phase * 2 - 1).abs;
				ramp = (ramp*100).clip(0,1);
				Mix(DelayC.ar(in, maxt, dt)*ramp * (1-(dt/maxt)).clip(0,1));//.pow(0.5);
			};
			var env = Amplitude.ar(in,0.1,0.1) / (Amplitude.ar(del,0.1,0.1)+1e-2);//Slew.ar(K2A.ar(route), 1/ramp, 1/ramp);//.lag(0.001);
			del = del * env.pow(0.5);
			// del!2
			del = Splay.ar(del);
			del// Mix(del)
		})
	});

	Ndef(\input, {
		var in = SoundIn.ar([0,1]);
		var param = \param.kr(0,0.02);
		Out.ar(~record_bus.index+8, in);
		in = BLowPass4.ar(in, (1-param.pow(3))*20000+20);
		in = HPF.ar(in, 50);
		in = FreqShift.ar(in, -0.5);
		in;
	});


	Ndef(\half).set(\in,Ndef(\input));
	Ndef(\double).set(\in,Ndef(\input));

	Ndef(\mixer).set(\in_1, Ndef(\half));
	Ndef(\mixer).set(\in_2, Ndef(\double));
	Ndef(\mixer).set(\in_3, Ndef(\input));

}
)

Recorder(s).record("/Users/victor/Music/SuperCollider Recordings/cnn.wav", ~record_bus.index, ~record_bus.numChannels);