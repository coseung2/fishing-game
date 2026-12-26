"""Independent verification of the GLB *as shipped*, not the generator's in-memory mesh.
The file stores glTF counterclockwise fronts; GroundTrial tests Godot's clockwise import.
"""
import argparse, hashlib, json, struct
from pathlib import Path
import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components

def audit(pos,norm,tri):
    unique,inv=np.unique(pos,axis=0,return_inverse=True)
    vtx=inv[tri]
    es=np.vstack([vtx[:,[0,1]],vtx[:,[1,2]],vtx[:,[2,0]]])
    owner=np.tile(np.arange(len(tri),dtype='i4'),3)
    order=np.lexsort((np.max(es,1),np.min(es,1)));loops=es[order].reshape(-1,2,2)
    assert np.all(loops[:,0,:]==loops[:,1,::-1]),'open, nonmanifold or inconsistent welded edge'
    nf=owner[order].reshape(-1,2)
    links=coo_matrix((np.ones(len(nf),'u1'),(nf[:,0],nf[:,1])),shape=(len(tri),len(tri)))
    count,label=connected_components(links,directed=False)
    p=pos[tri].astype('f8');face=np.cross(p[:,1]-p[:,0],p[:,2]-p[:,0]);area=np.linalg.norm(face,axis=1)
    assert area.min()>1.e-13,'degenerate triangle'
    front=np.einsum('fci,fi->fc',norm[tri],face/area[:,None])
    assert front.min()>.006,'shading normal enters incident face'
    vol6=np.einsum('fi,fi->f',p[:,0],np.cross(p[:,1],p[:,2]))
    volumes=np.bincount(label,weights=vol6)/6.
    assert np.all(volumes>1.e-13),'zero or inward component'
    # Edges occur twice after welding and faces have 3 sides. Euler genus:
    # 2*C - (V-E+F) = 2*sum(through-holes in all closed, orientable shells).
    genus=round((2*count-(len(unique)-len(es)/2+len(tri)))/2)
    return dict(triangles=len(tri),components=count,holes=genus,min_component_volume=float(volumes.min()),min_front_dot=float(front.min()))
def verify(path):
    b=path.read_bytes();magic,ver,total=struct.unpack_from('<4sII',b,0)
    assert magic==b'glTF' and ver==2 and total==len(b)
    n,tag=struct.unpack_from('<I4s',b,12);assert tag==b'JSON'
    j=json.loads(b[20:20+n]);data=b[28+n:]
    def read(key,dim):
        a=j['accessors'][key];v=j['bufferViews'][a['bufferView']]
        return np.frombuffer(data,{5126:'<f4',5123:'<u2'}[a['componentType']],count=a['count']*dim,offset=v.get('byteOffset',0)+a.get('byteOffset',0)).reshape(-1,dim)
    result={}
    for mesh in j['meshes']:
        node=mesh['primitives'][0];att=node['attributes']
        P=read(att['POSITION'],3);N=read(att['NORMAL'],3);F=read(node['indices'],1).reshape(-1,3)
        result[mesh['name']]=part=audit(P,N,F)
        if mesh['name'].startswith('laje'):assert part['holes']>=1
    assert len(result)==38
    # Non-vacuous negative controls: one reversed triangle, open shell, all
    # reversed with reversed normals. The last must fail component volume.
    p=np.array([[0,0,0],[1,0,0],[0,1,0],[0,0,1]],dtype=float)
    t=np.array([[0,2,1],[0,1,3],[0,3,2],[1,2,3]])
    q=p[t].reshape(-1,3);tt=np.arange(12).reshape(-1,3);nn=np.cross(q[tt[:,1]]-q[tt[:,0]],q[tt[:,2]]-q[tt[:,0]]);nn/=np.linalg.norm(nn,axis=1)[:,None];ns=np.repeat(nn,3,axis=0)
    assert audit(q,ns,tt)['components']==1
    for k in range(3):
        altered=tt.copy()
        if k==0:altered[0]=altered[0,::-1]
        if k==1:altered=altered[:-1]
        if k==2:altered=altered[:,::-1]
        try:audit(q,-ns if k==2 else ns,altered)
        except (AssertionError,ValueError):pass
        else:raise AssertionError('negative control passed')
    return dict(sha256=hashlib.sha256(b).hexdigest(),file_bytes=len(b),triangles=sum(r['triangles'] for r in result.values()),components=sum(r['components'] for r in result.values()),through_holes=sum(r['holes'] for r in result.values()),meshes=result)
if __name__=='__main__':
    cli=argparse.ArgumentParser();cli.add_argument('glb',type=Path);cli.add_argument('--json',type=Path);a=cli.parse_args()
    result=verify(a.glb)
    if a.json:a.json.write_text(json.dumps(result,indent=2)+'\n')
    print('binary audit:',{k:v for k,v in result.items() if k!='meshes'},'negative controls 3/3')
