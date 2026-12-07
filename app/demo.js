/* =====================================================================
   SCEA Guidal · MODE DÉMO
   Faux serveur qui imite Supabase avec des données fictives, gardées
   dans le navigateur. Activé seulement avec « ?demo » dans l'adresse.
   Ne touche jamais la vraie base.
   ===================================================================== */
(function(){
"use strict";
const KEY="guidal.demo.db",SKEY="guidal.demo.session";
const pad=n=>String(n).padStart(2,"0");
const iso=d=>d.getFullYear()+"-"+pad(d.getMonth()+1)+"-"+pad(d.getDate());

function seed(){
  let r=12345;const rnd=()=>(r=(r*16807)%2147483647)/2147483647;
  const db={_id:1000,
    profils:[{id:"demo-resp",identifiant:"admin",nom:"Responsable (démo)",role:"responsable",actif:true},
             {id:"demo-chef",identifiant:"julien",nom:"Julien M. (démo)",role:"chef",actif:true},
             {id:"demo-sup",identifiant:"sylvie",nom:"Sylvie D. (démo)",role:"superviseur",actif:true}],
    invitations:[],
    saisonniers:[["COSTA","Maria"],["DUBOIS","Marc"],["MARTINS","Rui"],["PEREIRA","Ana"],["SILVA","João"],["SOUSA","Paulo"],["FERREIRA","Inês"]]
      .map(([nom,prenom],i)=>({id:i+1,nom,prenom,actif:i<6})),
    legumes:[["Radis","Rabanete","colis"],["Oignons blancs","Cebola branca","colis"],["Oignons rouges","Cebola roxa","colis"],["Ciboule","Cebolinho","colis"],["Persil","Salsa","colis"],
      ["Persil scotch","Salsa scotch","unite"],["Épluchage","Descasque","heure"],["Plantation","Plantação","heure"],["Binage","Sacha","heure"],["Chou-fleur","Couve-flor","heure"],
      ["Chou vert","Couve verde","heure"],["Chou blanc","Couve branca","heure"],["Chou rouge","Couve roxa","heure"],["Courgette","Curgete","heure"],["Panais","Pastinaca","heure"],
      ["Céleri branche","Aipo","heure"],["Brocoli","Brócolos","heure"]].map(([nom,nom_pt,mode],i)=>({id:i+1,nom,nom_pt,mode,actif:true,ordre:i+1,bottes_par_colis:[25,15,15,12,40][i]||1})),
    tarifs:[],smic:[],recoltes:[],presences:[],journal_saisies:[]};
  const now=new Date(),y=now.getFullYear(),m=now.getMonth();
  const start=iso(new Date(y,m-1,1));
  const prix={1:0.28,2:0.43,3:0.43,4:0.5,5:0.15,6:0.35}; /* au colis : prix d'une botte */
  for(let id=1;id<=17;id++)db.tarifs.push({id:db._id++,legume_id:id,prix:prix[id]||12,depuis:start,bottes_par_colis:[25,15,15,12,40][id-1]||1});
  db.smic.push({depuis:start,taux:12});
  for(let d=new Date(y,m-1,1);d<=now;d.setDate(d.getDate()+1)){
    if(d.getDay()===0||d.getDay()===6)continue;
    const ds=iso(d);
    for(const s of db.saisonniers){
      if(!s.actif||rnd()<0.12)continue;
      const short=s.id===6&&rnd()<0.6;
      const md=rnd()<0.5?"07:00":"07:30",ad=rnd()<0.5?"13:00":"13:30",af=short?"15:00":(rnd()<0.5?"17:00":"16:30");
      const xa=rnd()<0.06; /* absent l'après-midi de temps en temps */
      db.presences.push({id:db._id++,date:ds,saisonnier_id:s.id,matin_debut:md,matin_fin:"12:00",am_debut:xa?null:ad,am_fin:xa?null:af,matin_absent:false,am_absent:xa,saisi_par:"demo-chef",corrige_par:null});
      const add=(l,q,periode)=>db.recoltes.push({id:db._id++,date:ds,saisonnier_id:s.id,legume_id:l,quantite:q,periode,saisi_par:"demo-chef",corrige_par:null});
      const mins=t=>{const [h,m]=t.split(":").map(Number);return h*60+m};
      if(s.id===2){add(8,(mins("12:00")-mins(md))/60,"matin");if(!xa)add(8,(mins(af)-mins(ad))/60,"am");continue}
      if(short){add(1,Math.round(2+rnd()*2),"matin");if(!xa)add(1,Math.round(2+rnd()*2),"am");continue}
      add([1,1,2,3,4,5][Math.floor(rnd()*6)],Math.round(8+rnd()*4),"matin");
      if(!xa)add([1,1,2,3,4,5][Math.floor(rnd()*6)],Math.round(5+rnd()*4),"am");
      if(s.id===3)add(6,Math.round(80+rnd()*60),"matin");
      if(!xa&&rnd()<0.6)add([7,9,10,15,16][Math.floor(rnd()*5)],[2,2.5,3][Math.floor(rnd()*3)],"am");
    }
  }
  return db;
}
let db;
try{db=JSON.parse(localStorage.getItem(KEY))}catch(e){}
if(!db||!db.presences||!db.legumes.length||db.legumes[0].bottes_par_colis==null||(db.recoltes[0]&&db.recoltes[0].periode==null))db=seed();
if(!db.journal_saisies)db.journal_saisies=[]; /* imite maj-07 */
/* imite maj-12 : colis de l'équipe pour les produits récoltés payés à l'heure.
   Données fictives : colis saisis pour environ 2 demi-journées sur 3 (les autres sont estimés dans Analytics). */
if(!db.colis_equipe){
  const CC=["Chou-fleur","Chou vert","Chou blanc","Chou rouge","Courgette","Panais","Céleri branche","Brocoli"];
  for(const l of db.legumes)l.compte_colis=l.mode==="heure"&&CC.includes(l.nom);
  db.colis_equipe=[];let r=777;const rnd=()=>(r=(r*16807)%2147483647)/2147483647;
  const rate={10:6,15:8,16:5},H={};
  for(const x of db.recoltes){if(!rate[x.legume_id])continue;const k=x.date+"|"+x.periode+"|"+x.legume_id;H[k]=(H[k]||0)+Number(x.quantite)}
  for(const [k,h] of Object.entries(H)){if(rnd()<0.33)continue;const [date,periode,lid]=k.split("|");
    db.colis_equipe.push({id:db._id++,date,periode,legume_id:Number(lid),colis:Math.round(h*rate[lid]*(0.85+rnd()*0.3)),saisi_par:"demo-chef",corrige_par:null})}
}
/* imite maj-13 : stock de colis en fin de mois (dernier jour travaillé). Données fictives : stock du mois précédent. */
const lastWork=(y,m)=>{const d=new Date(y,m+1,0);if(d.getDay()===0)d.setDate(d.getDate()-1);return iso(d)};
if(!db.stock_fin_mois){
  db.stock_fin_mois=[];const now=new Date(),d=lastWork(now.getFullYear(),now.getMonth()-1),mois=d.slice(0,8)+"01";let k=3;
  for(const l of db.legumes)if(l.mode==="colis"||(l.mode==="heure"&&l.compte_colis))
    db.stock_fin_mois.push({id:db._id++,mois,date:d,legume_id:l.id,colis:(k=(k*7+5)%29),saisi_par:"demo-chef",corrige_par:null,modifie_le:d+"T18:30:00Z"});
}
/* imite maj-10 : un compte superviseur dans les démos déjà enregistrées */
if(!db.profils.some(p=>p.id==="demo-sup"))db.profils.push({id:"demo-sup",identifiant:"sylvie",nom:"Sylvie D. (démo)",role:"superviseur",actif:true});
/* imite maj-06 : bottes par colis datées dans les tarifs */
for(const t of db.tarifs)if(t.bottes_par_colis==null){const l=db.legumes.find(x=>x.id==t.legume_id);t.bottes_par_colis=l&&l.mode==="colis"?l.bottes_par_colis:1}
const save=()=>{try{localStorage.setItem(KEY,JSON.stringify(db))}catch(e){}};
save();

let session=null;try{session=JSON.parse(sessionStorage.getItem(SKEY))}catch(e){}
const listeners=[];
const uid=()=>session&&session.user.id;
const role=()=>{const p=db.profils.find(x=>x.id===uid());return p&&p.actif?p.role:null};
const err=m=>({data:null,error:{message:m}});
const todayIso=()=>iso(new Date());
const daysAgo=n=>{const d=new Date();d.setDate(d.getDate()-n);return iso(d)};
const PRIVATE=["tarifs","smic","invitations","journal_saisies"];
/* imite le journal de maj-07 */
function jlog(table,action,before,after){
  if(table!=="recoltes"&&table!=="presences")return;const r=after||before;
  db.journal_saisies.push({id:db._id++,quand:new Date().toISOString(),par:uid(),table_nom:table,action,date:r.date,saisonnier_id:r.saisonnier_id,periode:r.periode||null,legume_id:r.legume_id||null,avant:before?{...before}:null,apres:after?{...after}:null});
}

function stamp(table,row,isNew,old){
  if(table==="stock_fin_mois")row.modifie_le=new Date().toISOString();
  if(table==="colis_equipe"||table==="stock_fin_mois"){if(isNew){row.saisi_par=uid();row.corrige_par=null}else{row.saisi_par=old.saisi_par;row.corrige_par=uid()!==old.saisi_par?uid():old.corrige_par}return}
  if(table!=="recoltes"&&table!=="presences")return;
  jlog(table,isNew?"INSERT":"UPDATE",isNew?null:old,row);
  if(isNew){row.saisi_par=uid();row.corrige_par=null}
  else{row.saisi_par=old.saisi_par;row.corrige_par=uid()!==old.saisi_par?uid():old.corrige_par}
}
function chefDateOk(table,date){
  if(table!=="recoltes"&&table!=="presences")return true;
  /* chef : de J-7 à J+7 (maj-11) */
  return role()==="responsable"||(role()==="chef"&&date>=daysAgo(7)&&date<=daysAgo(-7));
}

class Q{
  constructor(t){this.t=t;this.op="select";this.f=[];this.ord=[];this.rng=null;this.one=false;this.ret=false;this.p=null;this.opts={}}
  select(){if(this.op!=="select")this.ret=true;return this}
  eq(c,v){this.f.push(r=>String(r[c])===String(v));return this}
  gte(c,v){this.f.push(r=>r[c]>=v);return this}
  lte(c,v){this.f.push(r=>r[c]<=v);return this}
  order(c,o){this.ord.push([c,!(o&&o.ascending===false)]);return this}
  range(a,b){this.rng=[a,b];return this}
  maybeSingle(){this.one=true;return this}
  insert(p){this.op="insert";this.p=p;return this}
  upsert(p,o){this.op="upsert";this.p=p;this.opts=o||{};return this}
  update(p){this.op="update";this.p=p;return this}
  delete(){this.op="delete";return this}
  then(res,rej){return new Promise(r=>setTimeout(r,60)).then(()=>this.run()).then(res,rej)}
  run(){
    if(!uid())return err("permission denied");
    const t=this.t,rows=db[t];if(!rows)return err("table inconnue "+t);
    const isResp=role()==="responsable",isSup=role()==="superviseur";
    if(!role())return err("permission denied");
    const match=rows.filter(r=>this.f.every(fn=>fn(r)));
    if(this.op==="select"){
      let out=match;
      /* superviseur (maj-10) : lit les saisies, les prix, le SMIC et les comptes, comme le responsable */
      if(PRIVATE.includes(t)&&!isResp&&!(isSup&&(t==="tarifs"||t==="smic")))out=[];
      if(t==="profils"&&!isResp&&!isSup)out=out.filter(r=>r.id===uid());
      if((t==="recoltes"||t==="presences"||t==="colis_equipe"||t==="stock_fin_mois")&&!isResp&&!isSup)out=out.filter(r=>r.date>=daysAgo(7));
      out=out.slice().sort((a,b)=>{for(const [c,asc] of this.ord){const k=asc?1:-1;if(a[c]<b[c])return -k;if(a[c]>b[c])return k}return 0});
      if(this.rng)out=out.slice(this.rng[0],this.rng[1]+1);
      out=JSON.parse(JSON.stringify(out));
      return {data:this.one?(out[0]||null):out,error:null};
    }
    if(!isResp&&t!=="recoltes"&&t!=="presences")return err("new row violates row-level security policy");
    if(this.op==="insert"||this.op==="upsert"){
      const list=Array.isArray(this.p)?this.p:[this.p];const keys=(this.opts.onConflict||"").split(",").filter(Boolean);
      for(const p of list){
        if(!chefDateOk(t,p.date))return err("new row violates row-level security policy");
        const ex=keys.length?rows.find(r=>keys.every(k=>String(r[k])===String(p[k]))):(t==="invitations"?rows.find(r=>r.identifiant===p.identifiant):null);
        if(ex){Object.assign(ex,p)}
        else{const row={...p};if(row.id==null)row.id=t==="profils"?"demo-"+db._id++:db._id++;if(row.actif==null&&["saisonniers","legumes","profils"].includes(t))row.actif=true;stamp(t,row,true);rows.push(row)}
      }
      save();return {data:null,error:null};
    }
    if(this.op==="update"){
      for(const r of match){if(!chefDateOk(t,r.date))return err("permission denied");const old={...r};Object.assign(r,this.p);stamp(t,r,false,old)}
      save();return {data:this.ret?match.map(r=>({id:r.id})):null,error:null};
    }
    if(this.op==="delete"){
      for(const r of match)if(!chefDateOk(t,r.date))return err("permission denied");
      /* imite maj-09 : un produit avec des saisies ne peut pas être supprimé ; ses tarifs partent avec lui */
      if(t==="legumes"){const ids=match.map(r=>String(r.id));
        if(db.recoltes.some(r=>ids.includes(String(r.legume_id))))return {data:null,error:{message:'update or delete on table "legumes" violates foreign key constraint "recoltes_legume_id_fkey" on table "recoltes"',code:"23503"}};
        db.tarifs=db.tarifs.filter(r=>!ids.includes(String(r.legume_id)))}
      db[t]=rows.filter(r=>!match.includes(r));
      if(t==="saisonniers"){const ids=match.map(r=>String(r.id));for(const k of ["recoltes","presences"])db[k]=db[k].filter(r=>!ids.includes(String(r.saisonnier_id)))}
      save();return {data:this.ret?match.map(r=>({id:r.id})):null,error:null};
    }
  }
}

/* imite enregistrer_demi_journee (maj-05, contrôles ajoutés par maj-06, saisie à l'avance par maj-11) */
const mins=t=>{if(!t)return null;const [h,m]=String(t).slice(0,5).split(":").map(Number);return h*60+m};
function checkDemi({p_date,p_periode,p_debut,p_fin,p_absent,p_quantites}){
  if(p_periode!=="matin"&&p_periode!=="am")return "Période invalide";
  if(p_date>daysAgo(-7))return "Impossible d'enregistrer une saisie plus de 7 jours à l'avance";
  if(p_absent)return null;
  const qs=Object.entries(p_quantites||{}).map(([k,v])=>[k,Number(v)]);
  if(qs.some(([,v])=>v<0))return "Une quantité négative est impossible";
  const d=mins(p_debut),f=mins(p_fin);
  if(qs.some(([,v])=>v>0)&&(d==null||f==null))return "Horaires obligatoires pour enregistrer des quantités";
  if((d==null)!==(f==null))return "Horaires incomplets";
  if(d!=null&&f<=d)return "L'heure de fin doit être après l'heure de début";
  const hh=qs.reduce((s,[k,v])=>{const l=db.legumes.find(x=>x.id==k);return s+(l&&l.mode==="heure"&&v>0?v:0)},0);
  if(d!=null&&hh>(f-d)/60+1e-9)return "Les heures à l'heure dépassent la présence";
  return null;
}
function demiJournee(a){
  const {p_date,p_saisonnier,p_periode,p_debut,p_fin,p_absent,p_quantites}=a;
  if(!chefDateOk("recoltes",p_date))return err("new row violates row-level security policy");
  const c=checkDemi(a);if(c)return err(c);
  const abs=!!p_absent,sid=Number(p_saisonnier);
  const same=r=>r.date===p_date&&r.saisonnier_id==sid&&r.periode===p_periode;
  for(const [k,v] of Object.entries(p_quantites||{})){
    const ex=db.recoltes.find(r=>same(r)&&r.legume_id==k);
    if(Number(v)>0&&!abs){if(ex){if(Number(ex.quantite)!==Number(v)){const old={...ex};ex.quantite=Number(v);stamp("recoltes",ex,false,old)}}
      else{const row={id:db._id++,date:p_date,saisonnier_id:sid,legume_id:Number(k),quantite:Number(v),periode:p_periode};stamp("recoltes",row,true);db.recoltes.push(row)}}
    else if(ex){jlog("recoltes","DELETE",ex,null);db.recoltes=db.recoltes.filter(r=>r!==ex)}
  }
  if(abs){db.recoltes.filter(same).forEach(r=>jlog("recoltes","DELETE",r,null));db.recoltes=db.recoltes.filter(r=>!same(r))}
  let pr=db.presences.find(r=>r.date===p_date&&r.saisonnier_id==sid);
  if(!pr){pr={id:db._id++,date:p_date,saisonnier_id:sid,matin_debut:null,matin_fin:null,am_debut:null,am_fin:null,matin_absent:false,am_absent:false};stamp("presences",pr,true);db.presences.push(pr)}
  const d=abs?null:(p_debut||null),f=abs?null:(p_fin||null);
  const vals=p_periode==="matin"?{matin_debut:d,matin_fin:f,matin_absent:abs}:{am_debut:d,am_fin:f,am_absent:abs};
  if(Object.entries(vals).some(([k,v])=>pr[k]!==v)){const old={...pr};Object.assign(pr,vals);stamp("presences",pr,false,old)}
  if(!pr.matin_debut&&!pr.am_debut&&!pr.matin_absent&&!pr.am_absent)db.presences=db.presences.filter(r=>r!==pr);
  save();return {data:null,error:null};
}
/* imite corriger_journee (maj-06) : matin et après-midi ensemble, tout ou rien */
function corrigerJournee({p_date,p_saisonnier,p_matin,p_am}){
  if(role()!=="responsable")return err("Réservé au responsable");
  const args=[["matin",p_matin],["am",p_am]].map(([H,x])=>({p_date,p_saisonnier,p_periode:H,p_debut:x.debut,p_fin:x.fin,p_absent:!!x.absent,p_quantites:x.quantites||{}}));
  for(const x of args){const c=checkDemi(x);if(c)return err(c)}
  for(const x of args)demiJournee(x);
  return {data:null,error:null};
}
/* imite supprimer_compte (maj-10) : refusé si la personne a saisi ou corrigé quelque chose */
function supprimerCompte({p_user}){
  if(role()!=="responsable")return err("Réservé au responsable");
  if(p_user===uid())return err("Vous ne pouvez pas supprimer votre propre compte");
  if(!db.profils.some(p=>p.id===p_user))return err("Compte introuvable");
  const hit=r=>r.saisi_par===p_user||r.corrige_par===p_user;
  if(db.recoltes.some(hit)||db.presences.some(hit)||db.colis_equipe.some(hit)||db.stock_fin_mois.some(hit))return err("Compte avec des saisies : suppression impossible, désactivez-le");
  db.profils=db.profils.filter(p=>p.id!==p_user);save();return {data:null,error:null};
}
/* imite enregistrer_colis_equipe (maj-12) */
function colisEquipe({p_date,p_periode,p_colis}){
  if(role()!=="responsable"&&!(role()==="chef"&&p_date>=daysAgo(7)&&p_date<=daysAgo(-7)))return err("new row violates row-level security policy");
  if(p_periode!=="matin"&&p_periode!=="am")return err("Période invalide");
  if(p_date>daysAgo(-7))return err("Impossible d'enregistrer une saisie plus de 7 jours à l'avance");
  const qs=Object.entries(p_colis||{}).map(([k,v])=>[k,Number(v)]);
  if(qs.some(([,v])=>v<0))return err("Une quantité négative est impossible");
  if(qs.some(([k])=>{const l=db.legumes.find(x=>x.id==k);return !l||l.mode!=="heure"||!l.compte_colis}))return err("Colis de l'équipe : produit non prévu pour le comptage des colis");
  for(const [k,v] of qs){const ex=db.colis_equipe.find(r=>r.date===p_date&&r.periode===p_periode&&r.legume_id==k);
    if(v>0){if(ex){if(Number(ex.colis)!==v){const old={...ex};ex.colis=v;stamp("colis_equipe",ex,false,old)}}
      else{const row={id:db._id++,date:p_date,periode:p_periode,legume_id:Number(k),colis:v};stamp("colis_equipe",row,true);db.colis_equipe.push(row)}}
    else if(ex)db.colis_equipe=db.colis_equipe.filter(r=>r!==ex)}
  save();return {data:null,error:null};
}
/* imite enregistrer_stock (maj-13) */
function stock({p_date,p_colis}){
  const [y,m]=p_date.split("-").map(Number);
  if(p_date!==lastWork(y,m-1))return err("Stock : le stock se saisit le dernier jour travaillé du mois");
  if(p_date>todayIso())return err("Stock : impossible de saisir le stock à l'avance");
  if(role()!=="responsable"&&!(role()==="chef"&&p_date>=daysAgo(7)))return err("new row violates row-level security policy");
  const qs=Object.entries(p_colis||{}).map(([k,v])=>[k,Number(v)]);
  if(qs.some(([,v])=>v<0))return err("Une quantité négative est impossible");
  if(qs.some(([k])=>{const l=db.legumes.find(x=>x.id==k);return !l||!(l.mode==="colis"||(l.mode==="heure"&&l.compte_colis))}))return err("Stock : produit non prévu pour le stock de colis");
  const mois=p_date.slice(0,8)+"01";
  for(const [k,v] of qs){const ex=db.stock_fin_mois.find(r=>r.mois===mois&&r.legume_id==k);
    if(ex){if(Number(ex.colis)!==v){const old={...ex};ex.colis=v;ex.date=p_date;stamp("stock_fin_mois",ex,false,old)}}
    else{const row={id:db._id++,mois,date:p_date,legume_id:Number(k),colis:v};stamp("stock_fin_mois",row,true);db.stock_fin_mois.push(row)}}
  save();return {data:null,error:null};
}
/* imite effacer_journee (maj-06) */
function effacerJournee({p_date,p_saisonnier}){
  if(role()!=="responsable")return err("Réservé au responsable");
  const hit=r=>r.date===p_date&&r.saisonnier_id==p_saisonnier;
  for(const t of ["recoltes","presences"]){db[t].filter(hit).forEach(r=>jlog(t,"DELETE",r,null));db[t]=db[t].filter(r=>!hit(r))}
  save();return {data:null,error:null};
}

const setSession=s=>{session=s;try{s?sessionStorage.setItem(SKEY,JSON.stringify(s)):sessionStorage.removeItem(SKEY)}catch(e){}};
const emit=ev=>listeners.forEach(fn=>fn(ev,session));
window.GUIDAL_DEMO={
  reset(){try{localStorage.removeItem(KEY)}catch(e){}location.reload()},
  from:t=>new Q(t),
  rpc:async(name,args)=>{await new Promise(r=>setTimeout(r,80));
    if(name==="enregistrer_demi_journee")return demiJournee(args);
    if(name==="corriger_journee")return corrigerJournee(args);
    if(name==="effacer_journee")return effacerJournee(args);
    if(name==="supprimer_compte")return supprimerCompte(args);
    if(name==="enregistrer_colis_equipe")return colisEquipe(args);
    if(name==="enregistrer_stock")return stock(args);
    if(role()!=="responsable")return err("Réservé au responsable");
    if(name==="changer_identifiant"){const p=db.profils.find(x=>x.id===args.p_user);if(p){p.identifiant=args.p_ident;save()}return {data:null,error:null}}
    return {data:null,error:null}},
  auth:{
    getSession:async()=>({data:{session}}),
    onAuthStateChange:fn=>{listeners.push(fn);return {data:{subscription:{unsubscribe(){}}}}},
    signInWithPassword:async({email})=>{const id=email.split("@")[0];const p=db.profils.find(x=>x.identifiant===id);
      if(!p)return {error:{message:"Invalid login credentials"}};setSession({user:{id:p.id}});setTimeout(()=>emit("SIGNED_IN"),0);return {error:null}},
    signOut:async()=>{setSession(null);setTimeout(()=>emit("SIGNED_OUT"),0);return {error:null}}
  },
  channel:()=>({on(){return this},subscribe(){return this}}),
  removeChannel(){}
};
})();
