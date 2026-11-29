"""Consolidate untouched billing findings by authenticated Actions run identity."""
import hashlib
import json
import re
import provider_catalog

PATTERN = re.compile(r'^Observer: ([a-z0-9 ]+) – (KikiKari/(?:Projects|OpenClaw)) #(\d+)(?:/(\d+)/([0-9a-f-]{36}))?$', re.I)
FIELDS = ('labels', 'comments', 'attachments', 'children', 'relations', 'inverseRelations')
QUERY = '''query($filter:IssueFilter!,$after:String){issues(filter:$filter,first:100,after:$after){nodes{id identifier title description priority updatedAt estimate dueDate assignee{id} delegate{id} cycle{id} parent{id} state{type} labels(first:1){nodes{id}} comments(first:1){nodes{id}} attachments(first:1){nodes{id}} children(first:1){nodes{id}} relations(first:1){nodes{id}} inverseRelations(first:1){nodes{id}}} pageInfo{hasNextPage endCursor}}}'''

def eligible(i):
    m = PATTERN.fullmatch(i.get('title') or '')
    if not m or (i.get('state') or {}).get('type') != 'triage' or i.get('priority') not in (1,2,3,4): return None
    rule_match = re.search(r'Regel: `([a-z0-9_]+)`', i.get('description') or '')
    scope = m.group(3) + (('/'+m.group(4)+'/'+m.group(5)) if m.group(4) else '')
    body = i.get('description') or ''
    if not rule_match or ('Kennung: `'+scope+'`') not in body or '<!-- observer-finding:' not in body: return None
    if ('Repository: `'+m.group(2)+'`') not in body: return None
    rule=rule_match.group(1)
    if not provider_catalog.policy(rule)['known']: return None
    if any(i.get(k) is not None for k in ('assignee','delegate','cycle','parent','estimate','dueDate')): return None
    if any(not isinstance(i.get(k),dict) or i[k].get('nodes') != [] for k in FIELDS): return None
    return m.group(2),m.group(3),scope,rule

def process(api):
    project=api.PROJECT_IDS['abstractions']; cursor=None; groups={}
    while True:
        page=api.graphql(QUERY,{'filter':{'project':{'id':{'eq':project}},'state':{'type':{'eq':'triage'}}},'after':cursor})['issues']
        for i in page['nodes']:
            key=eligible(i)
            if key: groups.setdefault(key[:2],[]).append((i,key[2],key[3]))
        info=page['pageInfo']
        if not info['hasNextPage']: break
        nxt=info.get('endCursor')
        if not nxt or nxt==cursor: raise ValueError('invalid triage pagination')
        cursor=nxt
    result={'groups':0,'archived':0}
    for (repository,run), items in sorted(groups.items(), key=lambda group: (min(item[0]['priority'] for item in group[1]), group[0])):
        try:
            items.sort(key=lambda v:v[2]); marker='observer-actions-triage:'+repository+':'+run
            title='Observer: Actions-Lauf '+repository+' #'+run+' – Sammeltriage'
            priority=min(i['priority'] for i,scope,rule in items)
            entries=['* '+i['identifier']+' · `'+scope+'` · `'+rule+'` · Priorität '+str(i['priority'])+' · Aktion `'+provider_catalog.policy(rule)['action']+'`' for i,scope,rule in items]
            existing=api.matching_issue(project,marker,title)
            if len(items)<2 and not existing: continue
            if existing:
                previous=existing.get('description') or ''
                if '<!-- '+marker+' -->' not in previous or (existing.get('state') or {}).get('type') != 'triage': raise ValueError('summary identity or state mismatch')
                details=api.graphql('query($id:String!){issue(id:$id){id priority}}',{'id':existing['id']}).get('issue') or {}
                if details.get('id') != existing['id'] or details.get('priority') not in (1,2,3,4): raise ValueError('summary priority unavailable')
                priority=min(priority,details['priority'])
                body=previous
                additions=[(line,item) for line,(item,scope,rule) in zip(entries,items) if line not in previous]
                if additions:
                    detail='\n\n'.join(line+'\n\n### '+item['identifier']+'\n\n'+(item.get('description') or '') for line,item in additions)
                    body=previous.replace('<!-- '+marker+' -->',detail+'\n\n<!-- '+marker+' -->')
                    changed=api.graphql('mutation($id:String!,$input:IssueUpdateInput!){issueUpdate(id:$id,input:$input){success}}',{'id':existing['id'],'input':{'description':body,'priority':priority}})
                    if not (changed.get('issueUpdate') or {}).get('success'): raise ValueError('triage summary update unconfirmed')
            else:
                # Reuse one untouched finding when creating a new issue is blocked
                # by workspace quota; keep its original description verbatim.
                original=items[0][0]
                check=api.graphql(QUERY,{'filter':{'id':{'eq':original['id']}},'after':None})['issues']
                candidates=check.get('nodes') or []
                if check.get('pageInfo',{}).get('hasNextPage') or len(candidates)!=1 or candidates[0]!=original or not eligible(candidates[0]):
                    raise ValueError('triage canonical finding changed')
                snapshots=['### '+i['identifier']+'\n\n'+(i.get('description') or '') for i,scope,rule in items]
                body='GitHub-Actions-Lauf '+repository+' #'+run+'; katalogisierte Einzelbefunde.\n\n'+'\n'.join(entries)+'\n\n'+'\n\n'.join(snapshots)+'\n\n<!-- '+marker+' -->'
                changed=api.graphql('mutation($id:String!,$input:IssueUpdateInput!){issueUpdate(id:$id,input:$input){success}}',{'id':original['id'],'input':{'title':title,'description':body,'priority':priority}})
                if not (changed.get('issueUpdate') or {}).get('success'): raise ValueError('triage summary conversion unconfirmed')
            target_id = existing['id'] if existing else original['id']
            verified = api.graphql('query($id:String!){issue(id:$id){id title description state{type}}}', {'id': target_id}).get('issue')
            if (not verified or verified.get('id') != target_id or verified.get('title') != title
                    or (verified.get('state') or {}).get('type') != 'triage' or verified.get('description') != body):
                raise ValueError('triage summary readback mismatch')
            # Re-read entire triage snapshot; never archive if metadata or body changed.
            fresh={}; cur=None
            while True:
                page=api.graphql(QUERY,{'filter':{'project':{'id':{'eq':project}},'state':{'type':{'eq':'triage'}}},'after':cur})['issues']
                fresh.update({x['id']:x for x in page['nodes']})
                info=page['pageInfo']
                if not info['hasNextPage']: break
                nxt=info.get('endCursor')
                if not nxt or nxt==cur: raise ValueError('invalid triage pagination')
                cur=nxt
            for old,scope,rule in items:
                if old['id'] == verified.get('id'): continue
                current=fresh.get(old['id'])
                if current != old or not eligible(current): continue
                value=api.graphql('mutation($id:String!){issueArchive(id:$id){success}}',{'id':old['id']})
                if not (value.get('issueArchive') or {}).get('success'): raise ValueError('triage archival unconfirmed')
                result['archived']+=1
            result['groups']+=1
        except ValueError as error:
            if str(error) in {"linear_rate_limit", "linear_usage_limit", "linear_permission", "linear_unknown"}:
                raise
            result.setdefault("pending", []).append({"repository": repository, "run": run, "reason": str(error)})
    return result
