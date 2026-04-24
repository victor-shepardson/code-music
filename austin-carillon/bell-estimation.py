import marimo

__generated_with = "0.23.2"
app = marimo.App()


@app.cell
def _():
    import marimo as mo
    import matplotlib.pyplot as plt

    from tqdm import tqdm

    import math
    # from collections import defaultdict
    from dataclasses import dataclass, field

    import torch
    from torchcodec.decoders import AudioDecoder

    return AudioDecoder, dataclass, field, math, mo, plt, torch, tqdm


@app.cell
def _():
    fnames = ('/Users/victor/Library/CloudStorage/Dropbox/austin-carillon/Lurie_Carillon_samples_CC/LT_10_10_09.wav',)

    # fnames = (
        # '/Users/victor/Library/CloudStorage/Dropbox/austin-carillon/Lurie_Carillon_samples_CC/LT_10_10_04.wav',
        # '/Users/victor/Library/CloudStorage/Dropbox/austin-carillon/Lurie_Carillon_samples_CC/LT_10_10_11.wav',
    # )
    # C G

    # fnames = (
    #     '/Users/victor/Library/CloudStorage/Dropbox/austin-carillon/Lurie_Carillon_samples_CC/LT_10_10_08.wav',
    #     '/Users/victor/Library/CloudStorage/Dropbox/austin-carillon/Lurie_Carillon_samples_CC/LT_10_10_11.wav',
    #     '/Users/victor/Library/CloudStorage/Dropbox/austin-carillon/Lurie_Carillon_samples_CC/LT_10_10_17.wav',
    #     '/Users/victor/Library/CloudStorage/Dropbox/austin-carillon/Lurie_Carillon_samples_CC/LT_10_10_26.wav',
    # )
    # E G C# Bb
    return (fnames,)


@app.cell
def _(AudioDecoder, fnames, torch):
    # NOTE some of these files have a long fadeout ~ half second
    x = None
    for _fname in fnames:
        with open(_fname, 'rb') as _f: 
            _bytes = _f.read()
            _dec = AudioDecoder(_bytes)
            _x = _dec.get_all_samples()
            _x.data = _x.data.mean(0, keepdim=True)[:,:-_x.sample_rate//2]
            if x is None:
                x = _x
            else:
                assert x.sample_rate == _x.sample_rate
                if x.data.shape[-1] < _x.data.shape[-1]:
                    x.data = _x.data + torch.cat((x.data, torch.zeros(_x.data.shape[-1]-x.data.shape[-1])[None]), -1)
                else:
                    x.data = x.data + torch.cat((_x.data, torch.zeros(x.data.shape[-1]-_x.data.shape[-1])[None]), -1)
    _dec.metadata
    assert x is not None
    # x.data[...,10000] += 10
    data = x.data[:,:2**16]
    data.shape
    return data, x


@app.cell
def _(mo, x):
    mo.audio(x.data.numpy(), rate=x.sample_rate)
    return


@app.cell
def _(data, plt, torch):
    H = torch.fft.fft(data)
    H[:,0] = 0
    H[:,1:1+H.shape[-1]//2] *= 2
    H[:,1+H.shape[-1]//2+1:] = 0
    H = torch.fft.ifft(H)
    plt.plot(H.real[0,:500])
    plt.plot(H.imag[0,:500])
    H.shape, plt.plot(data[0,:500], alpha=0.5)
    return (H,)


@app.cell
def _(H, data, torch):
    N = data.shape[-1]
    # window = torch.blackman_window
    window = torch.hann_window
    f = torch.linspace(0,torch.pi,N//2+1)[None]
    D = window(N)
    Dh = window(N+1).diff()
    Dt = D * torch.linspace(-N/2, N/2, N) # window function zero centered
    # fft = lambda h: torch.fft.fft(data*h) / N**0.5
    fft = lambda h: torch.fft.fft(H*h)[:,:N//2+1] / N**0.5
    S = fft(D)
    Sh = fft(Dh) 
    St = fft(Dt)
    df = -(Sh/S).imag.nan_to_num()
    lambd = (Sh/S).real.nan_to_num()
    print(S.shape)
    return N, S, df, f, lambd


@app.cell
def _(N, S, torch):
    n_filt = N//256+1
    S_filt = torch.cat((S[:,:1].expand(-1,n_filt//2),S,S[:,-1:].expand(-1,n_filt//2)),-1).abs().unfold(-1,n_filt,1).median(-1).values
    return (S_filt,)


@app.cell
def _(S, S_filt, df, f, math, plt, x):
    _f = (f+df).T*x.sample_rate/2/math.pi
    plt.subplots(figsize=(16,6))
    plt.xscale('log')
    plt.xlim(20,22000)
    plt.yscale('log')
    plt.ylim(1e-5, S.abs().max())
    plt.vlines(_f, S_filt.T, S.abs().T)
    plt.vlines(_f, 0, S_filt.T, color='k')
    return


@app.cell
def _(S, S_filt, dataclass, df, f, field, lambd, math, torch, tqdm, x):
    # power = S.abs().pow(2)
    power = (S.abs()-S_filt).pow(2)
    noise_power = S_filt.pow(2)
    freq = (f+df).clip(0, math.pi)

    @dataclass
    class Bin:
        power: float
        freq: float
        lambd: float
        noise_power: float

        def __repr__(self):
            return f'power={self.power:10.4f}  freq={x.sample_rate/2/math.pi*self.freq:10.4f}  tau={1/self.lambd/x.sample_rate:10.4f}'

    @dataclass 
    class Cluster:
        count: int = 0
        power: float = 0.
        freq_power: float = 0.
        lambd_power: float = 0.
        bins: list = field(default_factory=list)

        @property
        def freq(self):
            return self.freq_power / (self.power+1e-10)

        @property
        def freq_hz(self):
            return self.freq / 2 / math.pi * x.sample_rate

        @property
        def lambd(self):
            return self.lambd_power / (self.power+1e-10)

        def add(self, _bin):
            self.freq_power += _bin.freq*_bin.power
            self.lambd_power += _bin.lambd*_bin.power
            self.power += _bin.power
            self.count += 1
            self.bins.append(_bin)

    bins = [Bin(_p,_w,_l,_n) for _p, _w, _l, _n in zip(power.flatten(), freq.flatten(), lambd.flatten(), noise_power.flatten())]
    bins = sorted(bins, key=lambda b: b.power, reverse=True)

    min_freq = 20 * math.pi *2 / x.sample_rate
    max_freq = 20000 * math.pi *2 / x.sample_rate

    clusters = [Cluster()]
    for _bin in tqdm(bins):
        _found = False
        # compute distance to each cluster and choose the best one (or new one)
        # TODO: incorporate: power difference, frequency difference, decay rate, noise floor, hard frequency limits
        # i.e. some bins cannot become a cluster, and must go into the closest cluster
        # can compute distance to self cluster, but it's an asymmetric distance
    
        _cl = min(clusters, key=lambda _cl: (_bin.freq - _cl.freq).abs()) # best cluster
        if _bin.freq > min_freq and _bin.freq < max_freq and _bin.power > _bin.noise_power*10: # can be a new cluster
            _dhz = (_bin.freq - _cl.freq).abs() / torch.pi * x.sample_rate/2
            if _dhz > 20: # best cluster is too far
                _cl = Cluster()
                clusters.append(_cl)
        _cl.add(_bin)

        # for _cl in clusters:
        #     _dhz = (_w - _cl.freq).abs() / torch.pi * x.sample_rate/2
        #     # _doct = (_w.log2() - _cl.freq.log2()).abs()
        #     # _dcts = _doct * 1200
        #     _db = (_p.log10() - _cl.power.log10()).abs()*10
        #     # if _dhz < 20: # critical difference in Hz
        #     # if _dcts < 100: # critical difference in cents
        #     # if _db/_doct > 30: # critical difference in db/oct
        #     if _db/_dhz > 0.1: # critical difference in db/hz
        #         _found = True
        #         break
        # if not _found:
            # _cl = Cluster()
            # clusters.append(_cl)
        # _cl.add(_bin)

    len(clusters)
    return clusters, power


@app.cell
def _(clusters):
    _cls = [cl for cl in clusters if cl.freq_hz > 500 and cl.freq_hz < 600]
    _cls[0].power, _cls[0].freq_hz, _cls[0].bins, 
    return


@app.cell
def _(S, clusters, df, f, math, plt, power, torch, x):
    plt.figure(figsize=(16,6))

    for _cl in clusters:
        _hz = _cl.freq/torch.pi*x.sample_rate/2
        _p = _cl.power
        plt.plot((_hz,_hz), (0,_p), color='orange')

    _f = ((f+df).T*x.sample_rate/2/math.pi)
    plt.xlim(20,22000)
    plt.ylim(5e-9, power.max()*5)
    plt.vlines(_f, 0, S.abs().pow(2).T, alpha=0.2)

    plt.xscale('log')
    plt.yscale('log')
    plt.gca()

    return


@app.cell
def _(clusters, plt, torch, x):
    plt.figure(figsize=(16,6))
    for _cl in clusters:
        _hz = _cl.freq/torch.pi*x.sample_rate/2
        plt.plot((_hz,_hz), (0,1/_cl.lambd/x.sample_rate))
    plt.xscale('log')
    # plt.yscale('log')
    plt.gca()
    return


@app.cell
def _(N, clusters, mo, plt, torch, x):
    _fig, _ax = plt.subplots(1,2,figsize=(12,4))

    _t = torch.arange(x.sample_rate * 15)
    _sig = torch.zeros(x.sample_rate * 15)
    for _cl in clusters:
        if _cl.lambd <= 0: continue
        _phi = torch.rand(1)*torch.pi*2
        _init = (_cl.power/N)**0.5 * _cl.lambd
        _tau = 1/_cl.lambd/x.sample_rate
        # print(_cl.freq_hz, _init.item(), _tau.item())
        _sig.add_(_init * (-_t * _cl.lambd).exp() * (_t * _cl.freq + _phi).sin())

    _ax[0].plot(_sig[:2000]/_sig.abs().max())
    _ax[0].plot(x.data[0,:2000]/x.data.abs().max())
    _ax[1].plot(_sig[-2000:]/_sig.abs().max())
    _ax[1].plot(x.data[0,-2000:]/x.data.abs().max())
    _fig, mo.audio(_sig[None].numpy(), rate=x.sample_rate), mo.audio(x.data.numpy(), x.sample_rate)
    return


@app.cell
def _(x):
    x.sample_rate/(2000/8)
    return


if __name__ == "__main__":
    app.run()
