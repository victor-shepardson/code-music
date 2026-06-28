(
MIDIClient.init;
MIDIIn.connectAll;
~grid_src = MIDIClient.sources.detect { |e| e.device.containsi("Grid") };
~grid_src.notNil.if{
	var msb = IdentityDictionary();
	MIDIdef.cc(\controller, {
		arg val, num, chan, src;
		var set = { |n,k,v| Ndef(n).set(k, v) };
		(num<32).if{
			msb[num+32] = val;
		}{
			val = msb[num]*128 +val /16383;
			// [\cc, val, num, chan].postln;
			switch(num)
			//pots
			{32}{set.(\synth, \k0, val)}
			{33}{set.(\synth, \k1, val)}
			{34}{set.(\synth, \k2, val)}
			{35}{set.(\synth, \k3, val)}
			//faders
			{36}{set.(\synth, \f0, val)}
			{37}{set.(\synth, \f1, val)}
			{38}{set.(\synth, \f2, val)}
			{39}{set.(\synth, \f3, val)}
		}
	}, chan:1, srcID:~grid_src.uid);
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

)



(
s.waitForBoot{
	l.postln;
	Ndef(\synth, {
		var k = [\k0,\k1,\k2,\k3].collect(_.kr(0,1e-2));
		var f = [\f0,\f1,\f2,\f3].collect(_.kr(0,1e-2));
		var osc = SinOsc.ar(2.pow(k * 10 + 4));
		Splay.ar((osc+(osc.rotate(1)*f.pow(2))).sin*f.pow(2)/2)
	}).play;
}
)