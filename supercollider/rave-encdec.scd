(
Server.supernova;
b = 128;
s.options.numInputBusChannels = 8;
s.options.hardwareBufferSize = b;
s.options.blockSize = b;
// s.options.inDevice = "16A";
// s.options.outDevice = "16A";
s.options.numWireBufs = 512;

"OMP_NUM_THREADS".setenv("1");

s.waitForBoot{

	NN.load(\drum, "/Users/victor/Dropbox/share/brave-elgiano/c128_r05_p40_light-drumset/version_0/checkpoints/c128_r05_p40_light-drumset_streaming.ts");
	NN.load(\blonk, "/Users/victor/Dropbox/share/brave-elgiano/087-jaap-v2-brave_211dc2c7e2/version_0/checkpoints/087-jaap-v2-brave_211dc2c7e2_streaming.ts");
	// NN.load(\blonk2, "/Users/victor/Dropbox/share/brave-elgiano/087-jaap-v2-brave_211dc2c7e2/version_0/checkpoints/087-jaap-v2-brave_211dc2c7e2_streaming.ts");
	g = ParGroup.new;

}
)

(
	Ndef(\test, {

	// var x = SoundIn.ar(0);
	var x = Saw.ar(48000/128/2);

	x = Limiter.ar(x*6.dbamp)*(-6).dbamp;

	// y = NN(\blonk, \forward).ar(x, bufferSize:128);
	// y = [y];
	y = 1.collect{NN(\blonk, \forward).ar(x, bufferSize:0)};

	y = Splay.ar(y);

	y = Limiter.ar(y);

	y
}).play;
)


// for testing supernova
(
	{
	// var x = SoundIn.ar(0);
	var x = Saw.ar(48000/128/2);

	x = Limiter.ar(x*6.dbamp)*(-6).dbamp;

	y = 1.collect{NN(\blonk, \forward).ar(x, bufferSize:0)};

	y = Splay.ar(y);

	y = Limiter.ar(y)*0.1;

}.play(g);
)
(
{
	// var x = SoundIn.ar(0);
	var x = Saw.ar(48000/128/2);

	x = Limiter.ar(x*6.dbamp)*(-6).dbamp;

	y = 1.collect{NN(\blonk2, \forward).ar(x, bufferSize:0)};

	y = Splay.ar(y);

	y = Limiter.ar(y)*0.1;
}.play(g);
)
(
{
	// var x = SoundIn.ar(0);
	var x = Saw.ar(48000/128/2);

	x = Limiter.ar(x*6.dbamp)*(-6).dbamp;

	y = 1.collect{NN(\drum, \forward).ar(x, bufferSize:0)};

	y = Splay.ar(y);

	y = Limiter.ar(y)*0.1;
}.play(g);
)

("/usr/bin/xattr -d -r com.apple.quarantine"+Platform.userExtensionDir.quote++"/nn.ar/").runInTerminal
