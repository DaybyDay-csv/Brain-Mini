#!/usr/bin/env python3
"""Mac-only advisory memory admission. Never allocates/reserves RAM or kills apps."""
import datetime as dt
import json
import math
import platform
import re
import subprocess
from pathlib import Path
from zoneinfo import ZoneInfo

BASE=Path(__file__).resolve().parent
POLICY=json.loads((BASE/'memory_policy.json').read_text())
GIB=1024**3
ALIASES=('small','main')
REASONS={'admissible','profile_disallows','pressure_low','headroom_low','telemetry_unavailable'}

def selected_profile(profile='auto', now=None, policy=POLICY):
    if profile!='auto':
        if profile not in policy['profiles']: raise ValueError('Unknown memory profile')
        return profile
    tz=ZoneInfo(policy['timezone']); hour=(now or dt.datetime.now(tz)).astimezone(tz).hour
    return 'night' if policy['night_start_hour']<=hour<policy['night_end_hour'] else 'hybrid'

def parse_metrics(vm, pressure, cache_discount=0.5):
    if not 0<=cache_discount<=0.5: raise ValueError('Invalid cache discount')
    p=re.search(r'page size of (\d+) bytes',vm)
    t=re.search(r'The system has (\d+) \(\d+ pages with a page size of (\d+)\)',pressure)
    f=re.search(r'System-wide memory free percentage:\s*(\d+)%',pressure)
    if not p or not t or not f or p[1]!=t[2]: raise ValueError('Missing or inconsistent memory metrics')
    size=int(p[1]); total=int(t[1]); pct=int(f[1]); pages={}
    for key in ('Pages free','Pages inactive','File-backed pages','Pages wired down','Pages occupied by compressor'):
        m=re.search(r'^'+re.escape(key)+r':\s*(\d+)\.?\s*$',vm,re.M)
        if not m: raise ValueError('Missing vm_stat counter')
        pages[key]=int(m[1])*size
    if total<=0 or not 0<=pct<=100 or any(v>total for v in pages.values()): raise ValueError('Invalid memory metrics')
    # File-backed and inactive might overlap imperfectly: discount min, never add both.
    # This is a conservative heuristic, not a guaranteed allocation or free percentage.
    free=pages['Pages free']; cache_proxy=min(pages['Pages inactive'],pages['File-backed pages'])
    estimate=min(max(0,total-pages['Pages wired down']-pages['Pages occupied by compressor']),free+cache_discount*cache_proxy)
    return {'physical_gib':round(total/GIB,3),'free_gib':round(free/GIB,3),'discounted_cache_gib':round(cache_discount*cache_proxy/GIB,3),'estimated_headroom_gib':round(estimate/GIB,3),'wired_gib':round(pages['Pages wired down']/GIB,3),'compressed_physical_gib':round(pages['Pages occupied by compressor']/GIB,3),'pressure_free_pct':pct}

def magnitude_cli(*args):
    if platform.system()!='Darwin': raise ValueError('Magnitude access only on Mac')
    binary=Path.home()/'.magnitude/bin/magnitude'
    if not binary.exists(): binary=Path('/Applications/Magnitude.app/Contents/Resources/magnitude')
    return subprocess.check_output([str(binary),*args],text=True,timeout=20)

def unavailable_runtime():
    return {'available_gib':None,'active_alias':None,'state':'unavailable','models':{}}

def runtime_snapshot(policy=POLICY):
    try:
        data=json.loads(magnitude_cli('hardware','--json')); h=data['hardware']
        if h['platform']!='MacOS': raise ValueError('Wrong runtime host')
        total=h['totalSystemMemoryBytes']; domain=next(v for v in h['memoryDomains'] if v['kind']=='System')
        available=domain['availableBytes'];
        if type(available) is not int or not 0<=available<=total: raise ValueError('Invalid native memory')
        active=data.get('currentModel') or {}; aid=active.get('modelId'); active_alias=None
        if aid: active_alias=next((k for k,v in policy['models'].items() if v['certified_model_id']==aid),'other')
        rs=active.get('acquisitionState',{}).get('residencyState',{}); tag=rs.get('_tag')
        # Only known loaded/ready states qualify; loading/failed/unknown never admit inference.
        state='unloaded' if not aid else ('loaded' if tag in ('Loaded','Ready','Running','Resident') else ('loading' if tag in ('Loading','Preparing') else 'unavailable'))
        models={}
        for alias,c in policy['models'].items():
            mid=c['certified_model_id'];
            if not mid: continue
            # If another model is present do not contact/load candidates or disturb the user.
            if aid and aid!=mid: continue
            val=active if aid==mid else json.loads(magnitude_cli('models','show',mid,'--json'))['model']
            a=val.get('servingState',{}).get('assessment',{}); served=a.get('served',{}); req=a.get('memory',{}).get('requiredSystemMemoryBytes')
            if type(req) is not int or req<1: continue
            models[alias]={'context_tokens':served.get('contextLength'),'required_gib':round(req/GIB,3),'revision':val.get('origin',{}).get('commit'),'installed':val.get('acquisitionState',{}).get('_tag')=='Installed','fits':a.get('_tag')=='Fits','id_match':val.get('modelId')==mid}
        return {'available_gib':round(available/GIB,3),'active_alias':active_alias,'state':state,'models':models}
    except (OSError,ValueError,TypeError,KeyError,StopIteration,subprocess.SubprocessError): return unavailable_runtime()

def evaluate(metrics, profile='auto', now=None, policy=POLICY, runtime=None):
    name=selected_profile(profile,now,policy); p=policy['profiles'][name]; models={}; runtime=runtime or unavailable_runtime()
    for alias in ALIASES:
        c=policy['models'][alias]; mm=runtime['models'].get(alias); cold=p['min_headroom_gib'][alias]; measured=c['measured_min_headroom_gib']; avail=runtime['available_gib']; can_load=False
        if cold is not None and measured is not None: cold=max(cold,measured)
        if cold is not None and mm is not None: cold=max(cold,mm['required_gib']+2)
        warm=runtime['active_alias']==alias and runtime['state']=='loaded'; required=p['resident_min_gib'] if warm else cold
        if metrics is None: reason='telemetry_unavailable'
        elif cold is None: reason='profile_disallows'
        elif not c['certified_model_id']: reason='model_not_certified'
        elif runtime['state']=='unavailable' or avail is None: reason='runtime_unavailable'
        elif runtime['active_alias'] not in (None,alias): reason='other_model_active'
        elif runtime['state']=='loading': reason='model_loading'
        elif not mm or not mm['installed'] or not mm['fits'] or not mm['id_match']: reason='model_not_assessed'
        elif mm['context_tokens']!=c['certified_context_tokens'] or mm['revision']!=c['certified_revision'] or mm['required_gib']>c['certified_required_gib']+0.25: reason='configuration_drift'
        elif metrics['pressure_free_pct']<p['min_pressure_free_pct']: reason='pressure_low'
        elif avail<required: reason='headroom_low'
        elif warm: reason='admissible'
        elif runtime['state']=='unloaded' and runtime['active_alias'] is None: reason='model_unloaded'; can_load=True
        else: reason='runtime_unavailable'
        models[alias]={'allowed':reason=='admissible','can_load':can_load,'required_gib':required,'reason':reason}
    return {'version':2,'profile':name,'sampled_at':dt.datetime.now(dt.timezone.utc).isoformat(),'status':'ok' if metrics is not None else 'unavailable','metrics':metrics,'runtime':runtime,'models':models}

def sample(profile='auto',policy=POLICY):
    if platform.system()!='Darwin': return evaluate(None,profile,policy=policy)
    try:
        vm=subprocess.check_output(['/usr/bin/vm_stat'],text=True,timeout=4); pressure=subprocess.check_output(['/usr/bin/memory_pressure','-Q'],text=True,timeout=4)
        metrics=parse_metrics(vm,pressure,policy['cache_discount'])
        runtime=runtime_snapshot(policy)
        if metrics is not None:
            # Magnitude hardware can be a stale cached snapshot (e.g. if its inference
            # backend cannot observe memory because the model volume is missing).
            # Report and gate with live OS headroom instead of that cached value.
            runtime=dict(runtime); runtime['available_gib']=metrics['estimated_headroom_gib']
        return evaluate(metrics,profile,policy=policy,runtime=runtime)
    except (OSError,ValueError,subprocess.SubprocessError): return evaluate(None,profile,policy=policy)

def quick_metrics(policy=POLICY):
    if platform.system()!='Darwin': return None
    vm=subprocess.check_output(['/usr/bin/vm_stat'],text=True,timeout=4)
    pressure=subprocess.check_output(['/usr/bin/memory_pressure','-Q'],text=True,timeout=4)
    return parse_metrics(vm,pressure,policy['cache_discount'])

def quick_sample(profile='auto',policy=POLICY,runtime=None):
    """Muestra rápida sin invocar la CLI de Magnitude; usa margen vivo de macOS."""
    if platform.system()!='Darwin': return evaluate(None,profile,policy=policy)
    try:
        metrics=quick_metrics(policy)
        rt=dict(runtime) if isinstance(runtime,dict) else unavailable_runtime()
        if metrics is not None:
            rt['available_gib']=metrics['estimated_headroom_gib']
        return evaluate(metrics,profile,policy=policy,runtime=rt)
    except (OSError,ValueError,subprocess.SubprocessError):
        return evaluate(None,profile,policy=policy)

def calibrated(alias,model_id,policy=POLICY):
    m=policy['models'][alias]
    return bool(model_id and m['certified_model_id']==model_id and isinstance(m['measured_min_headroom_gib'],(int,float)) and m['measured_min_headroom_gib']>0 and m['certified_context_tokens'] and m['certified_revision'] and m['certified_required_gib'])

def validate_report(report):
    if not isinstance(report,dict) or set(report)!={'version','profile','sampled_at','status','metrics','runtime','models'} or report['version']!=2 or report['profile'] not in POLICY['profiles'] or report['status'] not in ('ok','unavailable'): raise ValueError('Invalid memory report')
    stamp=dt.datetime.fromisoformat(report['sampled_at'])
    if stamp.utcoffset() is None or abs((dt.datetime.now(dt.timezone.utc)-stamp).total_seconds())>90: raise ValueError('Stale memory report')
    metrics=report['metrics']; keys={'physical_gib','free_gib','discounted_cache_gib','estimated_headroom_gib','wired_gib','compressed_physical_gib','pressure_free_pct'}
    def number(v,lo=0,hi=4096): return type(v) in (int,float) and math.isfinite(v) and lo<=v<=hi
    if report['status']=='unavailable':
        if metrics is not None: raise ValueError('Unavailable report must not include metrics')
    elif not isinstance(metrics,dict) or set(metrics)!=keys or any(not number(v) for v in metrics.values()) or not number(metrics['pressure_free_pct'],0,100) or not 0<metrics['physical_gib']<=4096 or metrics['estimated_headroom_gib']>metrics['physical_gib']: raise ValueError('Invalid memory metrics')
    runtime=report['runtime']
    if not isinstance(runtime,dict) or set(runtime)!={'available_gib','active_alias','state','models'} or runtime['active_alias'] not in (None,'small','main','other') or runtime['state'] not in ('unloaded','loading','loaded','unavailable') or not isinstance(runtime['models'],dict) or set(runtime['models'])-set(ALIASES): raise ValueError('Invalid runtime report')
    if runtime['available_gib'] is not None and (not number(runtime['available_gib']) or metrics and runtime['available_gib']>metrics['physical_gib']): raise ValueError('Invalid native memory')
    for value in runtime['models'].values():
        if not isinstance(value,dict) or set(value)!={'context_tokens','required_gib','revision','installed','fits','id_match'} or type(value['context_tokens']) is not int or not 1<=value['context_tokens']<=2000000 or not number(value['required_gib'],0.01) or not isinstance(value['revision'],str) or not re.fullmatch('[a-f0-9]{40,64}',value['revision']) or any(type(value[k]) is not bool for k in ('installed','fits','id_match')): raise ValueError('Invalid model telemetry')
    expected=evaluate(metrics,report['profile'],runtime=runtime)['models']
    if report['models']!=expected: raise ValueError('Model decisions do not match installed memory policy')
    return report
