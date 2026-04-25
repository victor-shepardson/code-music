import marimo

__generated_with = "0.23.2"
app = marimo.App()


@app.cell
def _():
    import marimo as mo
    import matplotlib.pyplot as plt

    from tqdm import tqdm

    import math, cmath
    from copy import deepcopy
    from dataclasses import dataclass, field
    from pathlib import Path

    import torch
    from torchcodec.decoders import AudioDecoder
    from torchcodec.encoders import AudioEncoder

    return (
        AudioDecoder,
        AudioEncoder,
        Path,
        cmath,
        dataclass,
        field,
        math,
        mo,
        plt,
        torch,
        tqdm,
    )


@app.cell
def _(Path, mo):
    # NOTE: audio files are numbered 0-59, but CSVs 0-60 (skipping 1)

    src: Path = Path(str(mo.cli_args().get('src') or '/Users/victor/Library/CloudStorage/Dropbox/austin-carillon/Lurie_Carillon_samples_CC/LT_10_10_0.wav'))

    bell_idx = int(src.stem.split('_')[-1])
    bell_idx = bell_idx + 1 if bell_idx else bell_idx

    fnames = (src,)

    # fnames = (
        # src/'LT_10_10_0.wav',
        # src/'LT_10_10_09.wav',
        # src/'LT_10_10_59.wav',
        # )

    # fnames = (
        # src/'LT_10_10_04.wav',
        # src/'LT_10_10_11.wav',
    # )
    # C G

    # fnames = (
    #     src/'LT_10_10_08.wav',
    #     src/'LT_10_10_11.wav',
    #     src/'LT_10_10_17.wav',
    #     src/'LT_10_10_26.wav',
    # )
    # E G C# Bb

    src
    return bell_idx, fnames, src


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
    end_data = x.data[:,-2**16-x.sample_rate:-x.sample_rate]
    data.shape
    return data, end_data, x


@app.cell
def _(mo, x):
    mo.audio(x.data.numpy(), rate=x.sample_rate)
    return


@app.cell
def _(data, end_data, plt, torch):
    def hilbert(data):
        H = torch.fft.fft(data)
        H[:,0] = 0
        H[:,1:1+H.shape[-1]//2] *= 2
        H[:,1+H.shape[-1]//2+1:] = 0
        H = torch.fft.ifft(H)
        return H
    H = hilbert(data)
    H_end = hilbert(end_data)
    plt.plot(H.real[0,:500])
    plt.plot(H.imag[0,:500])
    H.shape, plt.plot(data[0,:500], alpha=0.5)
    return H, H_end


@app.cell
def _():
    # idea: stabilize with multitaper?
    return


@app.cell
def _(H, H_end, data, plt, torch):
    N = data.shape[-1]
    # window = torch.blackman_window
    window = torch.hann_window
    # window = lambda N: (-torch.linspace(-2.5, 2.5, N)**2).exp()
    f = torch.linspace(0,torch.pi,N//2+1)[None]
    D = window(N)
    Dh = window(N+1).diff()
    Dt = D * torch.linspace(-N/2, N/2, N) # window function zero centered
    # fft = lambda h: torch.fft.fft(data*h) / N**0.5
    fft = lambda x, h: torch.fft.fft(x*h)[:,:N//2+1] / N**0.5
    S = fft(H,D)
    S_end = fft(H_end,D)
    Sh = fft(H,Dh) 
    St = fft(H,Dt)
    df = -(Sh/S).imag.nan_to_num()
    lambd = (Sh/S).real.nan_to_num()
    # plt.yscale('log')
    plt.plot(D)
    plt.plot(Dh*N/2)
    # plt.plot(torch.hann_window(N))
    # plt.plot(torch.blackman_window(N))
    S.shape, plt.gca()
    return N, S, S_end, df, f, lambd


@app.cell
def _(N, S, S_end, torch):
    n_filt = N//512+1
    # S_filt = torch.cat((S[:,:1].expand(-1,n_filt//2),S,S[:,-1:].expand(-1,n_filt//2)),-1).abs().unfold(-1,n_filt,1).median(-1).values
    S_filt = torch.cat((S_end[:,:1].expand(-1,n_filt//2),S_end,S_end[:,-1:].expand(-1,n_filt//2)),-1).abs().unfold(-1,n_filt,1).median(-1).values
    S_filt_quart = torch.cat((S[:,:1].expand(-1,n_filt//2),S,S[:,-1:].expand(-1,n_filt//2)),-1).abs().pow(0.25).unfold(-1,n_filt,1).mean(-1).pow(4)
    n_filt
    return S_filt, S_filt_quart


@app.cell
def _(S, S_filt, S_filt_quart, f, math, plt, x):
    # _f = (f+df).T*x.sample_rate/2/math.pi
    _f = f.T*x.sample_rate/2/math.pi
    plt.subplots(figsize=(16,6))
    plt.xscale('log')
    plt.xlim(20,22000)
    plt.yscale('log')
    plt.ylim(1e-12, S.abs().pow(2).max())
    plt.vlines(_f, 0, S.abs().pow(2).T)
    plt.vlines(_f, 0, S_filt_quart.T.pow(2), color='m')
    plt.vlines(_f, 0, S_filt.T.pow(2), color='k')
    return


@app.cell
def _(torch):
    torch.randn(3).quantile(0.5)
    return


@app.cell
def _(
    S,
    S_filt,
    S_filt_quart,
    cmath,
    dataclass,
    df,
    f,
    field,
    lambd,
    math,
    torch,
    tqdm,
    x,
):
    # power = S.abs().pow(2)
    power = (S.abs()-S_filt).pow(2)
    noise_power = S_filt_quart.pow(2)
    # noise_power = S_filt.pow(2)
    # noise_power = torch.max(S_filt, S_filt.quantile(0.05)).pow(2)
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
        power: float = 0. # power from fourier analysis + clustering
        freq_power: float = 0.
        lambd_power: float = 0.
        elements: list = field(default_factory=list)
        amp: complex = 0j # initial amplitude from final least-squares

        @property
        def freq(self):
            return self.freq_power / (self.power+1e-15)

        @property
        def freq_hz(self):
            return self.freq / 2 / math.pi * x.sample_rate

        @property
        def lambd(self):
            return self.lambd_power / (self.power+1e-15)

        @property
        def tau(self):
            return 1/self.lambd/x.sample_rate

        @property
        def power_posthoc(self):
            return self.tau * abs(self.amp)

        @property
        def amp_real(self):
            return abs(self.amp)

        @property
        def phi(self):
            return cmath.phase(self.amp)

        # TODO: return frequency-weighted loudness
        @property
        def loudness(self):
            return None

        def __repr__(self):
            return f'power={self.power:10.4f}  freq_hz={self.freq_hz:10.4f}  tau={1/self.tau:10.4f}  ({self.count})'

        def add(self, _bin):
            self.freq_power += _bin.freq*_bin.power
            self.lambd_power += _bin.lambd*_bin.power
            self.power += _bin.power
            self.count += 1
            self.elements.append(_bin)
            return self

    bins = [Bin(_p,_w,_l,_n) for _p, _w, _l, _n in zip(power.flatten(), freq.flatten(), lambd.flatten(), noise_power.flatten())]
    bins = sorted(bins, key=lambda b: b.power, reverse=True)

    min_freq = 20 * math.pi *2 / x.sample_rate
    max_freq = 20000 * math.pi *2 / x.sample_rate

    # TODO: how to require less tuning here?
    peak_noise_ratio = 100
    drop_noise_ratio = 10

    clusters = [Cluster()]
    for _bin in tqdm(bins):
        _found = False

        # drop bins which are likely noise
        if _bin.freq < min_freq or _bin.power < _bin.noise_power * drop_noise_ratio or _bin.lambd < 0: continue 
    
        _cl = min(clusters, key=lambda _cl: (_bin.freq - _cl.freq).abs()) # best cluster
        if _bin.freq < max_freq and _bin.power > _bin.noise_power*peak_noise_ratio: # can be a new cluster
            _dhz = (_bin.freq - _cl.freq).abs() / torch.pi * x.sample_rate/2
            _db = (_bin.power /_cl.power).log10().abs()*10
            if _dhz > 2: # best cluster is too far
            # if _db/_dhz < 1:
                _cl = Cluster()
                clusters.append(_cl)
        _cl.add(_bin)

    len(clusters)
    return Bin, Cluster, clusters, drop_noise_ratio, peak_noise_ratio, power


@app.cell
def _():
    # _cls = [cl for cl in clusters if cl.freq_hz > 500 and cl.freq_hz < 600]
    # _cls[0].power, _cls[0].freq_hz, _cls[0].bins, 
    return


@app.cell
def _(clusters):
    _max_cl = max(clusters, key=lambda _cl: _cl.power)
    clusters_pruned = []
    for _cl in clusters:
        if _cl.lambd <= 0: continue
        if _cl.power <= _max_cl.power*1e-10: continue
        clusters_pruned.append(_cl)
    len(clusters_pruned)
    return (clusters_pruned,)


@app.cell
def _(
    S,
    S_filt_quart,
    clusters_pruned,
    drop_noise_ratio,
    f,
    math,
    peak_noise_ratio,
    plt,
    power,
    torch,
    x,
):
    plt.figure(figsize=(16,6))

    for _cl in clusters_pruned:
        _hz = _cl.freq/torch.pi*x.sample_rate/2
        _p = _cl.power
        plt.plot((_hz,_hz), (0,_p), color='orange')

    # _f = ((f+df).T*x.sample_rate/2/math.pi)
    _f = ((f).T*x.sample_rate/2/math.pi)
    plt.xlim(20,22000)
    plt.ylim(1e-10, power.max()*5)
    plt.vlines(_f, 0, S.abs().pow(2).T, alpha=0.2)

    plt.plot(_f, S_filt_quart.T.pow(2)*peak_noise_ratio, color='k')
    plt.plot(_f, S_filt_quart.T.pow(2)*drop_noise_ratio, color='k')

    plt.xscale('log')
    plt.yscale('log')
    plt.gca()

    return


@app.cell
def _(clusters_pruned, plt, torch, x):
    plt.figure(figsize=(16,6))
    for _cl in clusters_pruned:
        _hz = _cl.freq/torch.pi*x.sample_rate/2
        plt.plot((_hz,_hz), (0,1/_cl.lambd/x.sample_rate))
    plt.xscale('log')
    # plt.yscale('log')
    plt.gca()
    return


@app.cell
def _(clusters_pruned):
    # min(clusters, key=lambda _cl: _cl.freq)
    [_cl.freq_hz for _cl in clusters_pruned]

    return


@app.cell
def _(math, plt, torch):
    def hz_bark(hz):
        return 13*math.atan(0.00076*hz) + 3.5*math.atan((hz/7500)**2)
    def masking_curve(bark):
        return 15.81+7.5*(bark+0.474)-17.5*(1+(bark+0.474)**2)**0.5
    
    _z = torch.linspace(-10,10,1000)
    plt.plot(_z, masking_curve(_z))
    return


@app.cell
def _(H, clusters_pruned, data, plt, torch):
    # Canfield-Dafilou and Werner use least squares to get (complex) amplitudes
    _t = torch.arange(data.shape[-1])
    _sig = torch.zeros((len(clusters_pruned), data.shape[-1]), dtype=torch.complex64)
    for _i,_cl in enumerate(clusters_pruned):
        _sig[_i] = (_t * (1j*_cl.freq - _cl.lambd)).exp()

    # (A,B)-> X s.t. AX = B
    # amp [1xK] x sines [KxN] = data [1xN]


    _sln = torch.linalg.lstsq(_sig.T, H.T)
    for _cl, _a in zip(clusters_pruned, _sln.solution.squeeze()):
        _cl.amp = _a

    plt.plot(_sig.T)
    return


@app.function
def synth(t, cluster):
    return cluster.amp * (t * (1j*cluster.freq - cluster.lambd)).exp()


@app.cell
def _(clusters_pruned, mo, plt, torch, x):
    _fig, _ax = plt.subplots(1,2,figsize=(12,4))

    _t = torch.arange(x.data.shape[-1])
    _sig = torch.zeros_like(_t).float()
    for _cl in clusters_pruned:
        _sig.add_(synth(_t, _cl).real)

    _ax[0].plot(_sig[:2000])
    _ax[0].plot(x.data[0,:2000])
    _ax[1].plot(_sig[-2000-x.sample_rate:-x.sample_rate])
    _ax[1].plot(x.data[0,-2000-x.sample_rate:-x.sample_rate])
    _fig, mo.audio(_sig[None].numpy(), rate=x.sample_rate), mo.audio(x.data.numpy(), x.sample_rate)
    return


@app.cell
def _(Cluster, clusters_pruned):
    # TODO: group nearby partials when computing the ghost bell
    partials = []
    # sort by power descending
    for _cl in sorted(clusters_pruned, key=lambda cl: -cl.power):

        if len(partials)==0:
            _partial = Cluster()
            partials.append(_partial)
        else:
            _partial = min(partials, key=lambda partial: (partial.freq - _cl.freq).abs()) # nearest partial

            if (_partial.freq_hz - _cl.freq_hz).abs() > 20:
                _partial = Cluster()
                partials.append(_partial)

        _partial.add(_cl)

    partials

    return (partials,)


@app.cell
def _(Bin, Cluster):
    def make_ghost(partials, up=True):
        _partials_sort = sorted(partials, key=lambda p: p.freq)
        ghost_partials = []
        for _p1,_p2 in zip(_partials_sort[:-1], _partials_sort[1:]):
            _p = Cluster()
            if not up:
                _p1,_p2 = _p2,_p1
            _interval = (_p2.freq/_p1.freq) ** 0.5
            for _e in _p1.elements:
                _cl = Cluster().add(Bin(_e.power, _e.freq * _interval, _e.lambd, 0.))
                _cl.amp = _e.amp
                _p.add(_cl)

            ghost_partials.append(_p)
        return ghost_partials

    return (make_ghost,)


@app.cell
def _(AudioEncoder, make_ghost, mo, partials, plt, src: "Path", torch, x):
    _fig, _ax = plt.subplots(1,2,figsize=(12,4))

    _t = torch.arange(x.data.shape[-1])
    _sig = torch.zeros_like(_t).float()

    ghost_partials = make_ghost(partials)

    _dest = src.parent.parent / (src.parent.name+'_negative') / src.name
    _dest.parent.mkdir(exist_ok=True)

    for _p in ghost_partials:
        for _cl in _p.elements:
            _sig.add_(synth(_t, _cl).real)  

    _ax[0].plot(_sig[:2000])
    _ax[0].plot(x.data[0,:2000])
    _ax[1].plot(_sig[-2000-x.sample_rate:-x.sample_rate])
    _ax[1].plot(x.data[0,-2000-x.sample_rate:-x.sample_rate])

    AudioEncoder(_sig[None], sample_rate=x.sample_rate).to_file(_dest)

    _fig, mo.audio(_sig[None].numpy(), rate=x.sample_rate), mo.audio(x.data.numpy(), x.sample_rate)
    return (ghost_partials,)


@app.cell
def _(AudioEncoder, make_ghost, mo, partials, plt, src: "Path", torch, x):
    _fig, _ax = plt.subplots(1,2,figsize=(12,4))

    _t = torch.arange(x.data.shape[-1])
    _sig = torch.zeros_like(_t).float()

    ghost_partials_down = make_ghost(partials, up=False)

    _dest = src.parent.parent / (src.parent.name+'_negative_down') / src.name
    _dest.parent.mkdir(exist_ok=True)

    for _p in ghost_partials_down:
        for _cl in _p.elements:
            _sig.add_(synth(_t, _cl).real)  

    _ax[0].plot(_sig[:2000])
    _ax[0].plot(x.data[0,:2000])
    _ax[1].plot(_sig[-2000-x.sample_rate:-x.sample_rate])
    _ax[1].plot(x.data[0,-2000-x.sample_rate:-x.sample_rate])

    AudioEncoder(_sig[None], sample_rate=x.sample_rate).to_file(_dest)

    _fig, mo.audio(_sig[None].numpy(), rate=x.sample_rate), mo.audio(x.data.numpy(), x.sample_rate)
    return (ghost_partials_down,)


@app.cell
def _(bell_idx, clusters_pruned, src: "Path"):
    (src.parent.parent / ('csv')).mkdir(exist_ok=True)
    with open(src.parent.parent / ('csv') / f'{bell_idx}.csv', 'w') as _f:
        for _cl in clusters_pruned:
            _f.write(f'{_cl.freq_hz}, {_cl.amp_real}, {_cl.tau}, {_cl.phi}\n')
    return


@app.cell
def _(bell_idx, ghost_partials, ghost_partials_down, src: "Path"):
    (src.parent.parent / ('csv_negative')).mkdir(exist_ok=True)
    with open(src.parent.parent / ('csv_negative') / f'{bell_idx}.csv', 'w') as _f:
        for _p in ghost_partials:
            for _cl in _p.elements:
                _f.write(f'{_cl.freq_hz}, {_cl.amp_real}, {_cl.tau}, {_cl.phi}\n')

    (src.parent.parent / ('csv_negative_down')).mkdir(exist_ok=True)
    with open(src.parent.parent / ('csv_negative_down') / f'{bell_idx}.csv', 'w') as _f:
        for _p in ghost_partials_down:
            for _cl in _p.elements:
                _f.write(f'{_cl.freq_hz}, {_cl.amp_real}, {_cl.tau}, {_cl.phi}\n')
    return


@app.cell
def _(ghost_partials, ghost_partials_down, partials, plt):
    plt.figure(figsize=(16,6))

    for _p in partials:
        for _s in _p.elements:
            plt.vlines(_s.freq_hz, 0, _s.power_posthoc, color='k')

    for _p in ghost_partials:
        for _s in _p.elements:
            plt.vlines(_s.freq_hz, 0, _s.power_posthoc, color='orange')

    for _p in ghost_partials_down:
        for _s in _p.elements:
            plt.vlines(_s.freq_hz, 0, _s.power_posthoc, color='blue')

    plt.xscale('log')
    plt.yscale('log')
    plt.gca()

    return


@app.cell
def _():
    return


if __name__ == "__main__":
    app.run()
