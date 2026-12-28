// Compile using rustc --edition=2021 -O main.rs. Never runs terrain_rs's main.
#[allow(dead_code)] #[path="../terrain_rs/src/grid.rs"] mod grid;
#[path="../terrain_rs/src/sha256.rs"] mod sha256;
use std::{env,fs,path::Path,io::Write};
use grid::Grid;
fn read_grid(path:&Path)->Grid{
    let mut g=Grid::new(91,10.,-450.);
    let txt=fs::read_to_string(path).unwrap();
    assert_eq!(txt.lines().count(),91);
    for (j,row) in txt.lines().enumerate(){
        let vals:Vec<f64>=row.split_whitespace().map(|x|x.parse::<f64>().unwrap()).collect();
        assert_eq!(vals.len(),91);
        for (i,&v) in vals.iter().enumerate(){assert!(v.is_finite());g.set(i,j,v);}
    }
    g
}
fn surface(h:f64,s:f64)->f64{
    if s>=0. {h.max(0.10)*(s/10.).min(1.)} else {-(0.15*(-s)).min(18.)}
}
// Human-readable decimal floats, with a canonical little-endian f32 digest for
// parity with terrain_rs and runtime readback. One text row per north→south row.
fn store(path:&Path,g:&Grid)->String{
    let mut json=String::from("[\n");let mut bytes=Vec::new();
    for j in 0..g.n{for i in 0..g.n{
        let v=g.at(i,j) as f32;bytes.extend(v.to_le_bytes());
        if i+j>0 {json.push(',');}json.push_str(&v.to_string());
    }json.push('\n');}
    json.push_str("]\n");
    fs::OpenOptions::new().write(true).create_new(true).open(path).unwrap().write_all(json.as_bytes()).unwrap();
    sha256::hex(&bytes)
}
fn main(){
    let a:Vec<_>=env::args().collect();assert_eq!(a.len(),3,"<prepared-dir> <NEW output dir>");
    let src=Path::new(&a[1]);let dst=Path::new(&a[2]);
    let dsm=read_grid(&src.join("dsm.tsv"));let shore=read_grid(&src.join("shore.tsv"));
    let mut h=dsm.clone();let mut land=0;
    for j in 0..91{for i in 0..91{
        let s=shore.at(i,j);let d=dsm.at(i,j);let t=surface(d,s);
        assert!((t>0.)==(s>0.));if s>0.{land+=1;} h.set(i,j,t);
    }}
    assert_eq!(land,5913);assert!(shore.sample(267.045057,23.675401)>10.);
    assert_eq!(h.world(90)-h.world(0),900.);
    fs::create_dir(dst).expect("output must be new; existing maps are never overwritten");
    let hs=store(&dst.join("height.json"),&h);let ss=store(&dst.join("shore.json"),&shore);
    for file in ["coast-source.json","horizon.json"]{fs::copy(src.join(file),dst.join(file)).unwrap();}
    let meta=format!(r#"{{
  "id":"dala_sunset","size":91,"cell":10,"origin":-450,"extent_m":900,
  "epsg":32652,"e0":445406,"n0":3847522,"z_axis":"south","units":"metres",
  "source_vertical":"EGM2008 DSM","water_y":0,"bathymetry":"synthetic gameplay only",
  "source_native_arcsec":1,"land_vertices":5913,"water_vertices":2368,
  "height_f32le_sha256":"{hs}","shore_f32le_sha256":"{ss}",
  "spot":{{"lat":34.7682,"lon":128.40632,"x":267.045057,"z":23.675401,"eye_m":1.59}},
  "camera":{{"azimuth_deg":240,"pitch_rad":-0.11,"vertical_fov_deg":68,"width":1920,"height":1080}},
  "look":"winter solstice, 17:10 KST, clear / weak horizon haze; proposed, no exact same-time match"
}}
"#);fs::write(dst.join("manifest.json"),meta).unwrap();
    println!("900m; 8281 vertices; land {land}; water {}; f32le height={hs} shore={ss}; h={:?}",8281-land,h.min_max());
}
#[test]fn synthetic_only_offshore(){assert_eq!(surface(150.,-1000.),-18.);assert_eq!(surface(80.,-1.),-0.15);assert_eq!(surface(80.,10.),80.);assert_eq!(surface(20.,5.),10.);assert_eq!(surface(12.,0.),0.);}
