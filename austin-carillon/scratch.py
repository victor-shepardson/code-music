import marimo

__generated_with = "0.23.2"
app = marimo.App()


@app.cell
def _():
    import marimo as mo
    import matplotlib.pyplot as plt

    import math
    from collections import defaultdict

    import torch
    from torchcodec.decoders import AudioDecoder

    return AudioDecoder, defaultdict, math, mo, plt, torch


@app.cell
def _():
    # TODO: compute phase (via group delay..?) and store complex magnitude
    # then sine contributions from different bins should contribute more than noise
    return


@app.cell
def _():
    # fname = '/Users/victor/Library/CloudStorage/Dropbox/austin-carillon/Lurie_Carillon_samples_CC/LT_10_10_0.wav'
    # fname = '/Users/victor/Library/CloudStorage/Dropbox/austin-carillon/Lurie_Carillon_samples_CC/LT_10_10_19.wav'
    # fname = '/Users/victor/Library/CloudStorage/Dropbox/austin-carillon/Lurie_Carillon_samples_CC/LT_10_10_32.wav'
    # fname = '/Users/victor/Library/CloudStorage/Dropbox/austin-carillon/Lurie_Carillon_samples_CC/LT_10_10_59.wav'
    return


@app.cell
def _():
    fnames = ('/Users/victor/Library/CloudStorage/Dropbox/austin-carillon/Lurie_Carillon_samples_CC/LT_10_10_09.wav',)


    # fnames = (
    #     '/Users/victor/Library/CloudStorage/Dropbox/austin-carillon/Lurie_Carillon_samples_CC/LT_10_10_04.wav',
    #     '/Users/victor/Library/CloudStorage/Dropbox/austin-carillon/Lurie_Carillon_samples_CC/LT_10_10_11.wav',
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
def _():
    # with open(fname, 'rb') as f_: 
    #     bytes = f_.read()
    # dec = AudioDecoder(bytes)
    # x = dec.get_all_samples()
    # x.data = x.data.mean(0, keepdim=True)
    # dec.metadata
    return


@app.cell
def _(AudioDecoder, fnames, torch):
    # NOTE some of these files have a long fadeout which messes up estimation of longest partial decay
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
    x.data = x.data[:,:x.sample_rate*4]
    return (x,)


@app.cell
def _(mo, x):
    mo.audio(x.data.numpy(), rate=x.sample_rate)
    return


@app.cell
def _():
    N = 4096*32
    overlap = 4#*2
    # eps = 1e-9
    return N, overlap


@app.cell
def _(plt, torch, x):
    H = torch.fft.fft(x.data)
    H[:,0] = 0
    H[:,1:1+H.shape[-1]//2] *= 2
    H[:,1+H.shape[-1]//2+1:] = 0
    # H[:,:H.shape[-1]//2] = 0
    # H[:,H.shape[-1]//2+1:] *= 2
    H = torch.fft.ifft(H)
    plt.plot(H.real[0,:500])
    plt.plot(H.imag[0,:500])
    H.shape, plt.plot(x.data[0,:500], alpha=0.5)
    return (H,)


@app.cell
def _():
    # plt.plot(S[0,:,1].real)
    # plt.plot(S[0,:,1].imag)
    return


@app.cell
def _(H, N, overlap, torch):
    window = torch.blackman_window
    f = torch.linspace(0,torch.pi,N//2+1)[None,:,None]
    D = window(N)
    Dh = window(N+1).diff()
    Dt = D * torch.linspace(-N/2, N/2, N) # window function zero centered
    # stft = lambda h: torch.stft(x.data, N, hop_length=N//overlap, window=h, return_complex=True, normalized=True, center=False)
    stft = lambda h: torch.stft(H, N, hop_length=N//overlap, window=h, return_complex=True, normalized=True, center=False)[:,:N//2+1]
    S = stft(D)
    Sh = stft(Dh) 
    St = stft(Dt)
    t = torch.arange(S.shape[-1])*N/overlap + N/2 # window centers start at N/2
    df = -(Sh/S).imag.nan_to_num()
    dt = (St/S).real.nan_to_num()
    lambd = (Sh/S).real.nan_to_num()
    print(S.shape)
    # plt.plot(D)
    # plt.plot(Dh*N/2)
    return D, S, df, dt, f, lambd, t


@app.cell
def _(t):
    t.shape
    return


@app.cell
def _(S, df, f, math, plt, t):
    _phi = t*(f+df) - S.log().imag 
    _phi = (_phi)%(2*math.pi)
    # plt.plot(_phi[0,1,0:100])
    plt.plot(_phi[0,32,0:100])
    # plt.plot(_phi[0,33,0:100])
    # plt.plot(_phi[0,31,0:100])
    plt.plot(_phi[0,64,0:100])
    return


@app.cell
def _(S, plt):
    plt.plot(S[0,32,50:100].log().imag)
    plt.plot(S[0,33,50:100].log().imag)
    plt.plot(S[0,34,50:100].log().imag)
    plt.plot(S[0,35,50:100].log().imag)
    plt.plot(S[0,36,50:100].log().imag)
    return


@app.cell
def _(S, plt):
    plt.yscale('log')
    plt.plot(S[0,:,32].abs())
    return


@app.cell
def _(S, df, f, lambd, math, plt, x):
    _,_ = plt.subplots(figsize=(12,12))
    plt.yscale('log')
    plt.ylim(20,20000)
    plt.xscale('symlog')
    _fr = (f+df)/2/math.pi*x.sample_rate
    # plt.scatter(lambd.flatten(), _fr.flatten(), marker='.', s=1)
    plt.plot((lambd[0]*S[0].abs()).sum(-1)/S[0].abs().sum(-1), _fr[0].mean(-1), color='k')
    plt.vlines(0, 20, 20000, color='orange')
    return


@app.cell
def _(N, dt, overlap, plt, torch):
    # plt.ylim(-N/2, N/2)
    plt.plot((dt[0,100]+torch.arange(dt.shape[-1])*N/overlap)[:100])
    return


@app.cell
def _(N, S, df, dt, f, math, overlap, plt, t, x):
    _fig, _ax = plt.subplots(figsize=(12,12))
    _ax.set_facecolor('k')
    plt.xlim(0, N*4)
    plt.ylim(20, 10000)
    plt.yscale('log')
    sl = slice(0,16)
    plt.scatter((t+dt)[...,sl].flatten(), (f+df)[...,sl].flatten()*x.sample_rate/math.pi/2, marker='.', s=4, c=S[...,sl].abs().pow(0.25).flatten(), cmap='viridis')
    plt.vlines((N/2, N/2+N/overlap), 20,1000, color='white', alpha=0.5)
    _ax
    return


@app.cell
def _(S, df, f, plt):
    _w = (f+df)[0,:,:20].median(-1).values
    _p = S.abs().pow(2)[0].max(-1).values.pow(1/4)
    plt.plot(_p*100, _w)
    plt.plot(_w)
    plt.gca()
    return


@app.cell
def _(S, plt):
    plt.imshow(S.abs().mean(0)[1:, :20].pow(1/4).numpy(), aspect='auto', origin='lower', cmap='Blues', interpolation='nearest')
    return


@app.cell
def _(S, plt):
    plt.plot(S.abs().pow(2).mean(0).max(-1).values.pow(1/4))
    return


@app.cell
def _(N, S, df, dt, f, math, plt, torch):
    # note "tfr" is only frequency reassigned
    ups = 16
    _L = (N//2+1)*8
    power = S[0].abs().pow(2)
    freq = (f+df)[0].clip(0, math.pi)
    phi = (dt[0]*freq - math.pi) % (2*math.pi) 
    tfr = torch.zeros(_L,df.shape[-1])
    index = (freq / torch.pi * _L).round().long().clip(0,_L-1)
    tfr.scatter_add_(0,index,power)
    w = tfr.sum(-1)
    plt.plot(w.pow(1/4))
    return freq, phi, power


@app.cell
def _(Sphi, f, math, plt, x):
    # plt.yscale('log')
    for _i in range(30, 35):
        # plt.plot(S.abs()[0,_i].T, label=f[:,_i]*x.sample_rate/2/math.pi)
        plt.scatter(Sphi[0,_i].real.T, Sphi[0,_i].imag.T, label=f[:,_i]*x.sample_rate/2/math.pi, marker='.', s=3)
    plt.legend()
    return


@app.cell
def _(phi, plt):
    _b = 32
    plt.scatter(phi[_b], phi[_b+1], marker='.')
    plt.scatter(phi[_b], phi[_b-1], marker='.')
    # plt.scatter(phi[_b*2], phi[_b*2+1], marker='.')
    # plt.scatter(phi[_b*3], phi[_b*3+1], marker='.')
    return


@app.cell
def _(S, phi):
    Sphi = S.abs() * (phi.cos() + phi.sin() * 1j)
    return (Sphi,)


@app.cell
def _(freq, plt, power, torch):
    # find number of bins with 99.99% of power
    # _cs = power.flatten().sort(descending=True).values.cumsum(0)
    # weight by frequency?
    _cs = (power * freq**0.25).flatten().sort(descending=True).values.cumsum(0)
    k = int(torch.searchsorted(_cs / _cs[-1], 0.9999).item())
    print(k)
    plt.plot(_cs[:20000])
    return (k,)


@app.cell
def _(freq, k, power, torch, x):
    # instead of scatter -- begin with highest power; assign to cluster if within C semitones else start new cluster
    _k = power.flatten().topk(k)
    _f = freq.flatten()
    # _Sphi = Sphi.flatten()
    clusters = {}
    for _p,_i in zip(_k.values, _k.indices):
        _w = _f[_i]
        # _p = _Sphi[_i]**2
        # print(_w)
        _found = False
        for _wc in clusters:
            _dhz = (_w - _wc).abs() / torch.pi * x.sample_rate/2
            # _dcts = (_w / _wc).log2().abs() * 1200
            if _dhz < 20: # critical difference in Hz
            # if _dcts < 100: # critical difference in cents
                clusters[_wc] += _p
                _found = True
                break
        if not _found:
            clusters[_w.item()] = _p

    len(clusters)
    return (clusters,)


@app.cell
def _(clusters, plt, torch, x):
    for _w, _p in clusters.items():
        _hz = _w/torch.pi*x.sample_rate/2
        plt.plot((_hz,_hz), (0,_p**0.5))
    plt.xscale('log')
    plt.yscale('log')
    plt.gca()
    return


@app.cell
def _(clusters, torch):
    # partials with 99.9% of power
    # pow_desc = sorted(clusters.values())[::-1]
    # weight by frequency
    pow_desc = sorted([p * w**0.25 for w,p in clusters.items()])[::-1]
    # pow_desc = sorted([p.abs() * w**0.25 for w,p in clusters.items()])[::-1]
    kp = int(torch.searchsorted((torch.tensor(pow_desc) / sum(pow_desc)).cumsum(0), 0.999).item())
    kp
    return (kp,)


@app.cell
def _(clusters, kp, plt, torch, x):
    # tones = sorted(clusters, key=clusters.__getitem__)[-kp:]
    tones = sorted(clusters, key=lambda k: clusters[k].abs())[-kp:]

    for _w in tones:
        _p = clusters[_w]
        _hz = _w/torch.pi*x.sample_rate/2
        plt.plot((_hz,_hz), (0,_p**0.5))
        # plt.plot((_hz,_hz), (0,_p.abs().sqrt()))
    plt.xscale('log')
    plt.yscale('log')
    plt.gca()
    return (tones,)


@app.cell
def _(clusters, mo, tones, torch, x):
    # NOTE may have precision issues
    t_samps = torch.arange(1,1.+x.data.shape[-1])
    y = torch.zeros_like(t_samps)
    for _w in tones:
        _p = clusters[_w]
        y.add_((t_samps * _w).sin() * _p**0.5)
        # y.add_((t_samps * _w).sin() * _p.abs().sqrt())
    mo.audio(y[None].numpy(), rate=x.sample_rate)
    return t_samps, y


@app.cell
def _(clusters, math, plt, tones, torch, x):
    tones_freq = sorted(tones)
    between_tones = {}
    for _l,_h in zip(tones_freq[:-1], tones_freq[1:]):
        _lp, _hp = clusters[_l], clusters[_h]
        _m = math.exp((math.log(_l) + math.log(_h)) / 2)
        between_tones[_m] = (_lp.abs() + _hp.abs()) /2
        # between_tones[_m] = _lp
        # between_tones[_m] = _hp
    
    for _w in tones:
        _p = clusters[_w]
        _hz = _w/torch.pi*x.sample_rate/2
        plt.plot((_hz,_hz), (0,_p**0.5), c='b')
        # plt.plot((_hz,_hz), (0,_p.abs().sqrt()), c='b')
    for _w, _p in between_tones.items():
        _hz = _w/torch.pi*x.sample_rate/2
        plt.plot((_hz,_hz), (0,_p**0.5), c='r')
        # plt.plot((_hz,_hz), (0,_p.abs().sqrt()), c='r')
    plt.xscale('log')
    plt.gca()
    return between_tones, tones_freq


@app.cell
def _(between_tones, clusters, math, mo, t_samps, tones_freq, torch, x):
    # NOTE: wrong base in logspace sounds interesting
    y_ = torch.zeros_like(t_samps)
    y_slide = torch.zeros_like(t_samps)
    _n = t_samps.shape[0]
    for _w0,(_w, _p) in zip(tones_freq[1:],between_tones.items()):
        y_.add_((t_samps * _w).sin() * _p**0.5)
        _p0 = clusters[_w0]
        y_slide.add_(torch.logspace(math.log10(_w0), math.log10(_w), _n).cumsum(0).sin() * torch.linspace(_p0, _p, _n)**0.5)
        # y_slide.add_(torch.logspace(math.log10(_w0), math.log10(_w), _n).cumsum(0).sin() * torch.linspace(_p0.abs().sqrt(), _p.abs().sqrt(), _n))
    for _w0,(_w, _p) in zip(tones_freq,between_tones.items()):
        _p0 = clusters[_w0]
        y_slide.add_(torch.logspace(math.log10(_w0), math.log10(_w), t_samps.shape[0]).cumsum(0).sin() * torch.linspace(_p0, _p, t_samps.shape[0])**0.5)
        # y_slide.add_(torch.logspace(math.log10(_w0), math.log10(_w), _n).cumsum(0).sin() * torch.linspace(_p0.abs().sqrt(), _p.abs().sqrt(), _n))
    mo.audio(y_[None].numpy(), rate=x.sample_rate)
    return y_, y_slide


@app.cell
def _(mo, x, y_slide):
    mo.audio(y_slide[None].numpy(), rate=x.sample_rate)
    return


@app.cell
def _(mo, x, y, y_):
    mo.audio((y_+y)[None].numpy(), rate=x.sample_rate)
    return


@app.cell
def _(S, mo, torch, x, y, y_):
    mo.audio((x.data + y_[None]*torch.linspace(0, 1/S.shape[-1], y.numel())).numpy(), rate=x.sample_rate)
    return


@app.cell
def _(S, mo, torch, x, y, y_slide):
    mo.audio((x.data + y_slide[None]*torch.linspace(0, 1/S.shape[-1], y.numel())).numpy(), rate=x.sample_rate)
    return


@app.cell
def _(bin_t, clusters, df, f, k, math, plt, power, tones, torch, x):
    fig, ax = plt.subplots(figsize=(20,5))

    _k = power.flatten().topk(k)

    _ym = power.flatten()[_k.indices].min().item()

    for _w in tones:
        _p = clusters[_w]
        _hz = _w/torch.pi*x.sample_rate/2
        plt.plot((_hz,_hz), (_ym/10,_ym/2), c='k')


    ax.set_xlim(20,20000)
    ax.set_ylim(_ym/10,10)
    ax.set_xscale('log')
    ax.set_yscale('log')
    ax.scatter((f+df).flatten()[_k.indices]/math.pi*x.sample_rate/2, power.flatten()[_k.indices], marker='.', s=1, alpha=1, c=bin_t.flatten()[_k.indices], cmap='rainbow')
    return


@app.cell
def _(N, defaultdict, freq, k, lambd, math, overlap, power, torch, x):
    # clustering preserving bin times
    _k = power.flatten().topk(k)
    _fs = freq.flatten()
    bin_t = torch.zeros_like(power)
    bin_t.add_(torch.arange(bin_t.shape[-1])[None] * N/overlap + N//2)
    _ts = bin_t.flatten()
    _ls = lambd.flatten()
    # _Sphi = Sphi.flatten()
    raw_clusters = {}
    for _p,_i, in zip(_k.values, _k.indices):
        _w = _fs[_i].item()
        _t = _ts[_i].item()
        _l = _ls[_i].item()
        # _p = _Sphi[_i].item()**2
        _found = False
        _v = torch.tensor([_p, _p*_w, _p*_l])
        for _wc in list(raw_clusters):
            _dhz = abs(_w - _wc) / math.pi * x.sample_rate/2
            if _dhz < 20: # critical difference in Hz
            # _dcts = abs(math.log2(_w / _wc)) * 1200
            # if _dcts < 100: # critical difference in cents
                raw_clusters[_wc][_t] += _v
                _found = True
                break
        if not _found:
            raw_clusters[_w] = defaultdict(float, {_t:_v})


    len(raw_clusters)
    return bin_t, raw_clusters


@app.cell
def _(raw_clusters, torch):
    # partials with 99.99% of power

    # freq: {t: power}
    def rc_power(w,cl):
        return sum(_v[0] for _v in cl.values())*w**0.25
        # return sum(abs(v) for v in cl.values())*w**0.25

    # [(w,p)]
    raw_clusters_wpower_freq = sorted([(rc_power(w,cl),w) for w,cl in raw_clusters.items()])[::-1]
    _raw_clusters_power = [p for p,w in raw_clusters_wpower_freq]

    kp_raw = int(torch.searchsorted((torch.tensor(_raw_clusters_power) / sum(_raw_clusters_power)).cumsum(0), 0.9999).item())
    kp_raw
    return kp_raw, raw_clusters_wpower_freq


@app.cell
def _(
    D,
    N,
    kp_raw,
    math,
    overlap,
    plt,
    raw_clusters,
    raw_clusters_wpower_freq,
    torch,
    x,
):
    partials = []
    for _,_w in raw_clusters_wpower_freq[:kp_raw]:
        _cl = raw_clusters[_w]
        _time = sorted(_cl.keys())
        _power = [_cl[t][0].item() for t in _time]

        _freq = sum(_cl[t][1] for t in _time) / sum(_power)
        _slope = -sum(_cl[t][2] for t in _time) / sum(_power)

        # _amp = [abs(_cl[t])**0.5 for t in _time]
        _time = torch.tensor(_time)[1:] # skip first bins
        _power = torch.tensor(_power)[1:] /overlap/D.mean()/ N**0.5
        # _amp = torch.tensor(_amp)[1:]
        # if len(_time) < 2: 
            # print('skip')
            # continue
        _logamp = _power.sqrt().log()
        # _logamp = _amp.log()
        _N = _time.shape[-1]
        _q = 4
        # _slope = (_logamp.diff()/_time.diff()).sort().values[1+_N//_q:-1-_N//_q].mean() # ignore extrema
        # _weight = (_power[:-1] + _power[1:])**0.5
        # _slope = (_weight*_logamp.diff()/_time.diff()).sum() / _weight.sum() # weight by power
        # _slope = torch.linalg.lstsq(_time[:,None]-_time.mean(), _logamp[:,None]-_logamp.mean()).solution[0]

        # _hz = _w/math.pi*x.sample_rate/2
        _hz = _freq/math.pi*x.sample_rate/2
        _tau_samps = (-1/_slope).item()
        _tau = _tau_samps/x.sample_rate
        # compute initial amplitude from decay + total power instead of extrapolating 
        _total_power = (_power.sum()).sqrt().item() * N
        # _total_power = (_amp.sum()/overlap/D.mean()).item()#/20
        # _total_power = (_amp.sum()*N/overlap/D.mean()).item() / 2# N**0.5 * 32
        # _init = (_total_power / _lambda)**0.5
        _init = (_total_power / _tau_samps)
        #
        _skip = _tau < 10/x.sample_rate or _tau > 60
        print(f'{_total_power=:12.4f}   {_hz=:10.4f}  {_init=:8.4f}    {_tau=:8.4f}   {_skip=}')
        if not _skip:
            partials.append((_hz, _init, _tau))

        def est(t):
            return _init * (-t/x.sample_rate/_tau).exp()
        plt.plot(_time, _power.sqrt(), label=_w)
        # plt.plot(_time, _amp, label=_w)
    
        # _ts = torch.linspace(_time.min(), _time.max(), 1000)
        # plt.plot(_ts, est(_ts), ls='--')

    plt.yscale('log')
    plt.xscale('log')
    # plt.ylim(1e-2, 1e1)
    # plt.legend()
    plt.gca()
    return (partials,)


@app.cell
def _(mo, partials, plt, torch, x):
    _t = torch.arange(x.sample_rate * 15)
    _sig = torch.zeros(x.sample_rate * 15)
    for _hz, _init, _lambda in partials:
        _phi = torch.rand(1)*torch.pi*2
        _sig.add_(_init * (-_t/x.sample_rate / _lambda).exp() * (_t * _hz / x.sample_rate * 2 * torch.pi + _phi).sin())

    plt.plot(_sig[:2000]/_sig.abs().max())
    plt.plot(x.data[0,:2000]/x.data.abs().max())
    plt.gca(), mo.audio(_sig[None].numpy(), rate=x.sample_rate), mo.audio(x.data.numpy(), x.sample_rate)
    return


if __name__ == "__main__":
    app.run()
