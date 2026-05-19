import marimo

__generated_with = "0.23.2"
app = marimo.App()


@app.cell
def _():
    from pathlib import Path
    import marimo as mo
    import torch
    import matplotlib.pyplot as plt
    import polars as pl
    from polars import col
    from torchcodec.encoders import AudioEncoder

    return AudioEncoder, Path, col, mo, pl, plt, torch


@app.cell
def _(Path):
    # csv_path = Path('/Users/victor/Library/CloudStorage/Dropbox/austin-carillon/csv')
    csv_path = Path('/Users/victor/Library/CloudStorage/Dropbox/austin-carillon/recordings-apr27/austin-recordings-edit/austin_csv')
    fnames = list(csv_path.glob("*.csv"))
    return csv_path, fnames


@app.cell
def _(col, fnames, pl):
    schema = {'freq':pl.Float32, 'amp':pl.Float32, 'tau':pl.Float32, 'phi':pl.Float32, 'bell':pl.Int32, 'partial':pl.Int32}
    df = pl.DataFrame(schema=schema)
    for _fname in fnames:
        _schema = schema.copy()
        _schema.pop('bell')
        _schema.pop('partial')
        _df = pl.read_csv(_fname, has_header=False, schema=_schema)
        _b = pl.Series('bell', values=[int(_fname.stem)]*len(_df), dtype=pl.Int32)
        _p = pl.Series('partial', values=range(len(_df)), dtype=pl.Int32)
        df = df.vstack(_df.hstack([_b, _p]))

    midi_0 = 8.18 
    df.insert_column(-1, (col('amp')*col('tau')).alias('power'))
    df.insert_column(-1, (2**((col('bell')+31)/12)*midi_0).alias('midi_f0'))
    df.insert_column(-1, (col('freq')/col('midi_f0')).alias('midi_ratio')) 
    df
    return df, midi_0


@app.cell
def _(col, df, midi_0, pl):
    _df = df.group_by('bell').agg(
        col('midi_ratio').min_by(col('midi_ratio').sub(1).abs()).alias('f0_tune'),
        col('midi_ratio').min_by(col('midi_ratio').sub(2).abs()).mul(1/2).alias('f1_tune')
        )
    tuning_ratio = _df['f1_tune'].mean()
    df.insert_column(-1, (2**((col('bell')+31)/12)*midi_0*tuning_ratio).alias('f0'))
    df.insert_column(-1, (col('freq')/col('f0')).alias('ratio')) 
    df.insert_column(-1, col('ratio').mul(10).round().cast(pl.Int32).alias('hbin')) # tenths of a partial

    return


@app.cell
def _(col, df, plt):
    # df.filter(df['bell']==0)
    # df.filter(df['power']==df['power'].max())
    _df = df.filter((col('power')==col('power').max()).over('bell'))
    plt.yscale('log')
    _ticks = [1/2,1,6/5,3/2,2,3]
    plt.yticks(_ticks, [str(t) for t in _ticks])
    plt.scatter(_df['bell'], _df['freq']/_df['f0'], marker='.')
    # plt.scatter(_df['bell'], _df['f0'], marker='.',s=4)

    return


@app.cell
def _(df, plt):
    plt.figure(figsize=(10,8))
    plt.yscale('log')
    _ticks = [1/8,1/4,1/2,1,3/2,2,12/5,3,4,5,6,7,8]
    plt.yticks(_ticks, [str(t) for t in _ticks])
    plt.scatter(df['bell'], df['freq']/df['f0'], marker='.',s=1)
    return


@app.cell
def _(col, df, plt):
    hbin_power = df.group_by('hbin', 'bell').agg(
        col('power').sum(),
        col('tau').max(),
        ((col('freq').log() * col('power')).sum() / col('power').sum()).exp(),
        col('f0').first()
    ).join(
        df.group_by('bell').agg(col('power').sum().alias('bell_power')),
    'bell')

    _fig,_ax = plt.subplots(1,3,figsize=(18,5))
    _ax[0].set_yscale('log')
    _ax[1].set_yscale('log')
    _ax[0].scatter(hbin_power['hbin'], hbin_power['power'], c=hbin_power['bell'], cmap='rainbow', marker='.', s=1)
    _ax[1].scatter(hbin_power['bell'], hbin_power['power'], c=hbin_power['hbin'], cmap='rainbow', marker='.', s=1)
    _ax[2].scatter(hbin_power['bell'], hbin_power['hbin'], s=hbin_power['power']*4)
    return (hbin_power,)


@app.cell
def _(df):
    set(range(df['hbin'].min(), df['hbin'].max())) - set(df['hbin'])
    return


@app.cell
def _(col, df, torch):
    _df = df.group_by('bell').agg(col('power').sum()).sort('bell')

    _a = torch.tensor(_df['bell']).float()
    _b = torch.tensor(_df['power'])[:,None].log()
    _a = torch.stack((_a,torch.ones_like(_a)),-1)
    _w,_b = torch.linalg.lstsq(_a,_b).solution.squeeze()
    return


@app.cell
def _(col, df, plt, torch):
    _df = df.group_by('bell').agg(col('power').sum()).sort('bell')

    _a = torch.tensor(_df['bell']).float()
    _b = torch.tensor(_df['power'])[:,None].log()
    _a = torch.stack((_a,torch.ones_like(_a)),-1)
    _w,_b = torch.linalg.lstsq(_a,_b).solution.squeeze()

    def bell_power(bell):
        return (bell*_w+_b).exp()
    
    plt.plot(_df['bell'], _df['power'], marker='.')
    _bells = torch.arange(10,110)
    plt.plot(_bells, bell_power(_bells))
    plt.yscale('log')
    plt.gca()

    return (bell_power,)


@app.cell
def _(col, hbin_power, plt, torch):
    _bells = torch.arange(10,110)
    for _hbin in (10,20,24,30,40):
        _df = hbin_power.filter(col('hbin')==_hbin).sort('bell')
        plt.plot(_df['bell'], _df['power'], marker='.', label=_hbin)

        _a = torch.tensor(_df['bell']).float()
        _b = torch.tensor(_df['power'])[:,None].log()
        _a = torch.stack((_a,torch.ones_like(_a)),-1)
        _w,_b = torch.linalg.lstsq(_a,_b).solution.squeeze()

        def _bell_power(bell):
            return (bell*_w+_b).exp()
        
        plt.plot(_bells, _bell_power(_bells))

    plt.yscale('log')
    plt.legend()
    plt.gca()

    return


@app.cell
def _(col, df, hbin_power, plt, torch):
    _bells = torch.arange(10,110)

    for _hbin in (10,20,24,30,40):
        _df = hbin_power.filter(col('hbin')==_hbin).sort('bell')
        _target = _df['power']/_df['bell_power']
        plt.plot(_df['bell'], _target, marker='.', label=_hbin)

        _missing = torch.tensor(list(set(df['bell']) - set(_df['bell'])), dtype=torch.float)
        print(_target)
        _mean = torch.ones_like(_missing) * _target.mean()

        # TODO: fill any missing bells with the mean observed value as a prior

        _a = torch.cat((torch.tensor(_df['bell']).float(), _missing))
        _b = torch.cat((torch.tensor(_target),_mean))[:,None].log()
        _a = torch.stack((_a**2*0,_a,torch.ones_like(_a)),-1)
        # _a = torch.stack((_a,torch.ones_like(_a)),-1)
        _w2,_w,_b = torch.linalg.lstsq(_a,_b).solution.squeeze()
        # _w,_b = torch.linalg.lstsq(_a,_b).solution.squeeze()

        def _bell_power(bell):
            return (bell*bell*_w2 + bell*_w + _b).exp()
            # return (bell*_w + _b).exp()
        
        plt.plot(_bells, _bell_power(_bells))

    plt.yscale('log')
    plt.legend()
    plt.gca()

    return


@app.cell
def _(col, df, hbin_power, plt, torch):
    _bells = torch.arange(10,110)

    for _hbin in (10,20,24,30,40):
        _df = hbin_power.filter(col('hbin')==_hbin).sort('bell')
        _target = _df['freq']/_df['f0']/_df['hbin']
        plt.plot(_df['bell'], _target, marker='.', label=_hbin)

        _missing = torch.tensor(list(set(df['bell']) - set(_df['bell'])), dtype=torch.float)
        _mean = torch.ones_like(_missing) * _target.mean()

        # TODO: fill any missing bells with the mean observed value as a prior

        _a = torch.cat((torch.tensor(_df['bell']).float(), _missing))
        _b = torch.cat((torch.tensor(_target),_mean))[:,None].log()
        _a = torch.stack((_a**2*0,_a,torch.ones_like(_a)),-1)
        # _a = torch.stack((_a,torch.ones_like(_a)),-1)
        _w2,_w,_b = torch.linalg.lstsq(_a,_b).solution.squeeze()
        # _w,_b = torch.linalg.lstsq(_a,_b).solution.squeeze()

        def _bell_power(bell):
            return (bell*bell*_w2 + bell*_w + _b).exp()
            # return (bell*_w + _b).exp()
        
        plt.plot(_bells, _bell_power(_bells))

    plt.yscale('log')
    plt.legend()
    plt.gca()

    return


@app.cell
def _(col, hbin_power, plt, torch):
    _bells = torch.arange(10,110)

    # for _hbin in (10,20,24,30,40):
    for _hbin in range(10):
        _df = hbin_power.filter(col('hbin')==_hbin).sort('bell')
        plt.plot(_df['bell'], _df['tau'], marker='.', label=_hbin)

        _a = torch.tensor(_df['bell']).float()
        _b = torch.tensor(_df['tau'])[:,None].log()
        _a = torch.stack((_a,torch.ones_like(_a)),-1)
        _w,_b = torch.linalg.lstsq(_a,_b).solution.squeeze()

        def _bell_tau(bell):
            return (bell*_w+_b).exp()
        
        plt.plot(_bells, _bell_tau(_bells))

    plt.yscale('log')
    plt.legend()
    plt.gca()

    return


@app.cell
def _(bell_power, col, df, hbin_power, pl, torch):
    hbin_pow_params = {}
    hbin_tau_params = {}
    for _hbin,_df in hbin_power.group_by('hbin'):
        _missing = torch.tensor(list(set(df['bell']) - set(_df['bell'])), dtype=torch.float)
    
        _feature = torch.cat((torch.tensor(_df['bell']).float(), _missing))
        _ones = torch.ones_like(_feature)

        _target = _df['tau']
        _mean = torch.full_like(_missing, _target.mean())
        _a = torch.stack((_feature,_ones),-1)
        _b = torch.cat((torch.tensor(_target), _mean))[:,None].log()
        hbin_tau_params[_hbin[0]]  = torch.linalg.lstsq(_a,_b).solution.squeeze()

        # fill any missing bells with the mean observed value as a prior
        _target = _df['power']/_df['bell_power']
        _mean = torch.full_like(_missing, _target.mean())
        _b = torch.cat((torch.tensor(_target), _mean))[:,None].log()
        _a = torch.stack((_feature,_ones),-1)
        hbin_pow_params[_hbin[0]] = torch.linalg.lstsq(_a,_b).solution.squeeze()

    def estimate_bell(bell):
        proto_idx = df['bell'].unique().min_by((col('bell')-bell).abs())
        proto = df.filter(col('bell')==proto_idx).clone()
        ratio = 2**((bell-proto_idx)/12)
        bell_pow = bell_power(bell) # total power of bell
        logits = []

        #power logits
        for _hbin, _df in proto.group_by('hbin', maintain_order=True):
            hbin = _hbin[0]
            logitpow_w, logitpow_b = hbin_pow_params[hbin]
            logits.append(bell * logitpow_w + logitpow_b)
        hbin_powers = torch.tensor(logits).softmax(0) # hbin power as proportion of total

        sines: pl.DataFrame|None = None
        for (_hbin, _df), hbin_pow in zip(proto.group_by('hbin', maintain_order=True), hbin_powers):
            hbin = _hbin[0]

            logtau_w, logtau_b = hbin_tau_params[hbin]
            hbin_tau = (logtau_b + bell * logtau_w).exp()

            hbin_sines = _df.select(
                col('freq') * ratio, # TODO model hin frequency structure
                col('power') / col('power').sum() * hbin_pow * bell_pow,
                col('tau') / col('tau').max() * hbin_tau
            )
            hbin_sines.insert_column(-1, (col('power')/col('tau')).alias('amp'))
            if sines is None:
                sines = hbin_sines
            else:
                sines.extend(hbin_sines)

        assert sines is not None
        return sines.sort('freq')

    estimate_bell(47)        
    return (estimate_bell,)


@app.cell
def _(torch):
    rate = 48000
    def synth(df, N, sr=rate):
        t = (torch.arange(N)/sr)[:,None]
        amp = torch.tensor(df['amp'])
        freq = torch.tensor(df['freq'])
        tau = torch.tensor(df['tau'])
        return (amp * (t * (1j*freq*2*torch.pi - 1/tau)).exp()).sum(-1).real

    return rate, synth


@app.cell
def _(col, df, mo, rate, synth):
    _a = synth(df.filter(col('bell')==46), rate*10, rate)
    mo.audio(_a[None].numpy(),rate=rate)
    return


@app.cell
def _(estimate_bell, mo, rate, synth):
    _a = synth(estimate_bell(22), rate*10, rate)
    mo.audio(_a[None].numpy(),rate=rate)
    return


@app.cell
def _(AudioEncoder, Path, col, csv_path, estimate_bell, rate, synth):
    # _dest: Path = Path(str(mo.cli_args().get('src') or '/Users/victor/Library/CloudStorage/Dropbox/austin-carillon/subcarillon'))
    _dest: Path = csv_path.parent / 'subcarillon'
    _dest_csv: Path = csv_path.parent / 'subcarillon_csv'
    _dest.mkdir(exist_ok=True)
    _dest_csv.mkdir(exist_ok=True)

    for _bell in list(range(10,46))+[47,49]:
        _df = estimate_bell(_bell)
        _sig = synth(_df, rate*30, rate)
        AudioEncoder(_sig[None], sample_rate=rate).to_file(_dest/f'{_bell}.wav'.replace('-', 'm'))
        _df.select(
            col('freq'),
            col('amp'),
            col('tau'),
        ).write_csv(_dest_csv/f'{_bell}.csv', include_header=False)

    return


@app.cell
def _():
    return


if __name__ == "__main__":
    app.run()
