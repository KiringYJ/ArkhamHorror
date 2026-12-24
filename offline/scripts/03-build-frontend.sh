#!/usr/bin/env bash
# =============================================================================
# 03-build-frontend.sh - Build frontend
# Install locked dependencies and build the frontend in offline/_deps/frontend/.
# =============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/utils.sh"

init_paths
activate_deps_path

FRONTEND_DIR="${PROJECT_ROOT}/frontend"
FRONTEND_OUTPUT="${DEPS_DIR}/frontend"        # Unified output location: offline/_deps/frontend/

# ── Build frontend ────────────────────────────────────────────────────────────

inject_script() {
    python3 -c '
import sys
from pathlib import Path

page = Path(sys.argv[1])
html = page.read_text(encoding="utf-8")
if "</body>" not in html:
    sys.exit("Missing closing body tag in offline frontend")
page.write_text(html.replace("</body>", "<script>" + sys.stdin.read() + "</script></body>", 1), encoding="utf-8")
' "$1"
}

build_frontend() {
    step "Building frontend (→ ${FRONTEND_OUTPUT})"

    if [ ! -d "$FRONTEND_DIR" ]; then
        die "Frontend directory does not exist: $FRONTEND_DIR"
    fi
    require_frontend_node
    export VITE_ASSET_HOST=""
    local cache_script="${SCRIPT_DIR}/frontend_cache.py"
    if python3 "$cache_script" check; then
        info "Frontend sources and cached artifacts match, skipping build"
        return 0
    elif [ "$?" -ne 1 ]; then
        die "Unable to validate the frontend cache"
    fi

    pushd "$FRONTEND_DIR" > /dev/null
    npm ci --ignore-scripts --prefer-offline --cache "$DEPS_DIR/npm-cache"
    node scripts/locale-catalog/generator-launcher.mjs generate.mjs

    # Run the lifecycle explicitly so postbuild sees the final, injected HTML.
    npm run prebuild
    npm --ignore-scripts run build -- --outDir "$FRONTEND_OUTPUT" --emptyOutDir
    popd > /dev/null

    # 3. Verify artifacts
    if [ -d "$FRONTEND_OUTPUT" ]; then
        local dist_files
        dist_files="$(find "${FRONTEND_OUTPUT}" -type f | wc -l | tr -d ' ')"
        info "  ✓ Frontend build finished, produced ${dist_files} files → ${FRONTEND_OUTPUT}/"

        if [ -f "${FRONTEND_OUTPUT}/index.html" ]; then
            info "  ✓ index.html generated"
        else
            warn "  ! index.html not found; please check the frontend build configuration"
        fi
    else
        die "  ✗ Frontend build failed: ${FRONTEND_OUTPUT} does not exist"
    fi

    # 4. Inject the CDN image detection script (only into dist/index.html, without touching source files)
    local index_html="${FRONTEND_OUTPUT}/index.html"
    if [ -f "$index_html" ]; then
        substep "Injecting CDN image cloud-badge detection script ..."
        inject_script "$index_html" << 'CDNJS'
(function(){
  var BADGE_KEY='arkham_show_cdn_badge';
  var cloudSVG='<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M17.5 19H9a7 7 0 1 1 6.71-9h1.79a4.5 4.5 0 1 1 0 9Z"/></svg>';
  var cdnPaths=new Set();

  function isEnabled(){return localStorage.getItem(BADGE_KEY)==='1'}

  // Extract card code from image path, e.g. /img/arkham/cards/01104.avif -> 01104
  function cardCodeFromPath(path){
    var m=path.match(/\/img\/arkham\/cards\/([^/.]+)/);
    return m?m[1]:null;
  }

  // Build ArkhamDB link from card code
  function arkhamDbUrl(code){return 'https://zh.arkhamdb.com/card/'+code}

  // Extract pathname from a full URL so different URL formats share the same matching key
  function getPath(url){
    var a=document.createElement("a");
    a.href=url;
    return a.pathname;
  }

  function addBadge(img,path){
    if(!isEnabled())return;
    if(img.dataset.cdnBadged)return;
    img.dataset.cdnBadged="1";
    var code=cardCodeFromPath(path);
    if(!code)return;
    // Wrap the image in a span so the badge is positioned relative to the image instead of the parent container
    var wrap=document.createElement("span");
    wrap.style.position="relative";
    wrap.style.display="inline-block";
    wrap.style.lineHeight="0";
    var cs=getComputedStyle(img);
    if(cs.verticalAlign)wrap.style.verticalAlign=cs.verticalAlign;
    img.parentNode.insertBefore(wrap,img);
    wrap.appendChild(img);
    var b=document.createElement("span");
    b.innerHTML=cloudSVG;
    var linkUrl=arkhamDbUrl(code);
    b.title=(localStorage.getItem('language')==='zh-tw'
      ? '此圖片來自 CDN。點擊以在 ArkhamDB 查看。'
      : 'CDN image — click to view on ArkhamDB')+'\n'+linkUrl;
    b.setAttribute("style","position:absolute;top:4px;right:4px;width:22px;height:22px;background:rgba(255,255,255,0.82);border-radius:4px;cursor:pointer;display:flex;align-items:center;justify-content:center;color:#555;font-size:12px;z-index:100;box-shadow:0 1px 3px rgba(0,0,0,0.12)");
    b.onclick=function(e){e.stopPropagation();window.open(linkUrl,"_blank")};
    wrap.appendChild(b);
  }

  function removeBadges(){
    document.querySelectorAll('[data-cdn-badged]').forEach(function(img){
      var wrap=img.parentNode;
      if(wrap&&wrap.tagName==='SPAN'&&wrap.querySelector('span[style]')){
        wrap.parentNode.insertBefore(img,wrap);
        wrap.remove();
      }
      delete img.dataset.cdnBadged;
    });
  }

  function scanAll(){
    if(!isEnabled())return;
    document.querySelectorAll("img").forEach(function(img){
      var path=getPath(img.src);
      if(cdnPaths.has(path))addBadge(img,path);
    });
  }

  // Listen for setting changes from settings UI
  window.addEventListener('cdn-badge-toggle',function(){
    if(isEnabled()){scanAll()}else{removeBadges()}
  });

  try{
    var po=new PerformanceObserver(function(list){
      list.getEntries().forEach(function(e){
        var path=getPath(e.name);
        // Only handle resources under /img/ (exclude CSS/JS/fonts and other non-image resources)
        if(path.indexOf("/img/")===-1)return;
        if(!e.serverTiming)return;
        var hit=false;
        for(var i=0;i<e.serverTiming.length;i++){
          if(e.serverTiming[i].name==="cdn"){hit=true;break}
        }
        if(!hit)return;
        cdnPaths.add(path);
        scanAll();
      });
    });
    po.observe({type:"resource",buffered:true});

    var mo=new MutationObserver(function(mutations){
      if(!isEnabled())return;
      mutations.forEach(function(m){
        m.addedNodes.forEach(function(node){
          if(node.tagName==="IMG"){
            var path=getPath(node.src);
            if(cdnPaths.has(path))addBadge(node,path);
          }
          if(node.querySelectorAll){
            node.querySelectorAll("img").forEach(function(img){
              var path=getPath(img.src);
              if(cdnPaths.has(path))addBadge(img,path);
            });
          }
        });
      });
    });
    mo.observe(document.documentElement,{childList:true,subtree:true});
    // Fallback scan: wait 3 seconds so asynchronously loaded images are also processed
    setTimeout(scanAll,3000);
  }catch(e){}
})();
CDNJS
        info "  ✓ CDN detection script injected"

        # 5. Inject card hover zoom feature (settings UI + CSS hover effect)
        substep "Injecting card hover zoom feature ..."
        inject_script "$index_html" << 'ZOOMJS'
(function(){
  var KEY='arkham_card_hover_zoom';
  var OPTIONS=[0,10,15,20,30,40,50,70];
  var DEFAULT=70;

  function applyZoom(){
    var v=+(localStorage.getItem(KEY)||DEFAULT);
    var s=v>0?(1+v/100):1;
    document.documentElement.style.setProperty('--card-hover-zoom',String(s));
  }
  applyZoom();

  // Global CSS for hover zoom
  var style=document.createElement('style');
  style.textContent=[
    '#zoom-settings input[type="radio"]{display:unset;accent-color:var(--spooky-green)}'
  ].join('\n');
  document.head.appendChild(style);

  // Adjust overlay: apply scale + translate to keep it within viewport
  var _adjusting=false;
  function adjustOverlays(){
    if(_adjusting)return;
    _adjusting=true;
    var overlays=document.querySelectorAll('.card-overlay');
    var vh=window.innerHeight;
    var vw=window.innerWidth;
    var s=parseFloat(getComputedStyle(document.documentElement).getPropertyValue('--card-hover-zoom'))||1;
    if(s<=1){
      overlays.forEach(function(el){el.style.transform='';el.style.transformOrigin=''});
      _adjusting=false;
      return;
    }
    overlays.forEach(function(el){
      // Remove our transform to read the true layout position set by Vue
      el.style.transform='none';
      el.style.transformOrigin='';
      // Force layout recalc
      var rect=el.getBoundingClientRect();
      var scaledH=rect.height*s;
      var scaledW=rect.width*s;

      // Calculate shift needed to keep scaled overlay within viewport
      var shiftY=0;
      if(rect.top+scaledH>vh) shiftY=vh-(rect.top+scaledH);  // shift up if bottom overflows
      if(rect.top+shiftY<0) shiftY=-rect.top;                 // clamp: don't go above viewport top

      var shiftX=0;
      if(rect.left+scaledW>vw) shiftX=vw-(rect.left+scaledW); // shift left if right overflows
      if(rect.left+shiftX<0) shiftX=-rect.left;               // clamp: don't go past left edge

      el.style.transformOrigin='top left';
      el.style.transform='translate('+shiftX+'px,'+shiftY+'px) scale('+s+')';
    });
    _adjusting=false;
  }

  // Schedule adjustment with debounce; run multiple times to handle Vue async positioning
  var _aoTimer=null;
  function scheduleAdjust(){
    if(_aoTimer)return;
    _aoTimer=requestAnimationFrame(function(){
      _aoTimer=null;
      adjustOverlays();
      // Re-run after a short delay in case Vue updated position asynchronously
      setTimeout(adjustOverlays,50);
      setTimeout(adjustOverlays,150);
    });
  }

  // Observe both new nodes AND style attribute changes (Vue sets top/left via style)
  new MutationObserver(function(mutations){
    if(_adjusting)return;
    var dominated=false;
    for(var i=0;i<mutations.length;i++){
      var m=mutations[i];
      if(m.type==='attributes'&&m.target.classList&&m.target.classList.contains('card-overlay')){dominated=true;break}
      if(m.type==='childList'){
        for(var j=0;j<m.addedNodes.length;j++){
          var n=m.addedNodes[j];
          if(n.classList&&n.classList.contains('card-overlay')){dominated=true;break}
          if(n.querySelectorAll&&n.querySelectorAll('.card-overlay').length){dominated=true;break}
        }
      }
      if(dominated)break;
    }
    if(dominated)scheduleAdjust();
  }).observe(document.body,{childList:true,subtree:true,attributes:true,attributeFilter:['style']});

  // Inject settings section when on /settings page (hash mode: /#/settings)
  function injectSettingsUI(){
    if(!/\/settings/.test(location.hash||location.pathname))return;
    var traditional=localStorage.getItem('language')==='zh-tw';
    var language=traditional?'zh-tw':'en';
    var existing=document.getElementById('zoom-settings');
    if(existing){
      if(existing.lang===language)return;
      existing.remove();
      document.getElementById('cdn-badge-settings')?.remove();
    }
    var container=document.querySelector('.page-content');
    if(!container)return;
    var sections=container.querySelectorAll('section.box');
    if(sections.length<1)return;

    // --- Card Hover Zoom section ---
    var current=+(localStorage.getItem(KEY)||DEFAULT);
    var section=document.createElement('section');
    section.id='zoom-settings';
    section.lang=language;
    section.className='box column';
    section.innerHTML='<h3 style="font-size:1.4em;font-weight:bold;color:var(--title);text-transform:uppercase;font-family:teutonic,sans-serif">'+(traditional?'滑鼠懸停時放大卡牌':'Card Hover Zoom')+'</h3>'
      +'<p style="color:var(--title);opacity:0.8">'+(traditional?'遊戲中將游標移到卡牌上時，卡圖會依所選比例放大。':'Scale percentage when hovering over card images in game')+'</p>'
      +'<div class="row" style="gap:12px;flex-wrap:wrap">'+OPTIONS.map(function(v){
        var checked=v===current?' checked':'';
        return '<label style="display:flex;align-items:center;gap:6px;color:var(--title);cursor:pointer"><input type="radio" name="cardZoom" value="'+v+'"'+checked+'>'+(v===0?(traditional?'關閉':'Off'):'+'+v+'%')+'</label>';
      }).join('')+'</div>';

    sections[0].after(section);

    section.querySelectorAll('input[name="cardZoom"]').forEach(function(radio){
      radio.addEventListener('change',function(){
        localStorage.setItem(KEY,this.value);
        applyZoom();
      });
    });

    // --- CDN Badge toggle section ---
    if(!document.getElementById('cdn-badge-settings')){
      var cdnSection=document.createElement('section');
      cdnSection.id='cdn-badge-settings';
      cdnSection.lang=language;
      cdnSection.className='box column';
      var cdnEnabled=localStorage.getItem('arkham_show_cdn_badge')==='1';
      cdnSection.innerHTML='<h3 style="font-size:1.4em;font-weight:bold;color:var(--title);text-transform:uppercase;font-family:teutonic,sans-serif">'+(traditional?'CDN 圖示':'CDN Badge')+'</h3>'
        +'<p style="color:var(--title);opacity:0.8">'+(traditional?'在從 CDN 載入的卡圖上顯示雲朵圖示。點擊圖示即可開啟 ArkhamDB。':'Show a cloud icon on card images loaded from CDN (click to open ArkhamDB)')+'</p>'
        +'<label style="display:flex;align-items:center;gap:8px;color:var(--title);cursor:pointer">'
        +'<input type="checkbox" id="cdn-badge-toggle"'+(cdnEnabled?' checked':'')+' style="accent-color:var(--spooky-green)">'
        +(traditional?'顯示 CDN 圖示':'Show CDN badge')+'</label>';
      section.after(cdnSection);
      cdnSection.querySelector('#cdn-badge-toggle').addEventListener('change',function(){
        localStorage.setItem('arkham_show_cdn_badge',this.checked?'1':'0');
        window.dispatchEvent(new Event('cdn-badge-toggle'));
      });
    }
  }

  // Detect Vue Router navigation (hash mode uses hashchange; history mode uses pushState/popstate)
  window.addEventListener('hashchange',function(){setTimeout(injectSettingsUI,150)});
  var _pushState=history.pushState;
  history.pushState=function(){_pushState.apply(this,arguments);setTimeout(injectSettingsUI,150)};
  window.addEventListener('popstate',function(){setTimeout(injectSettingsUI,150)});

  // MutationObserver for Vue rendering (settings UI injection)
  new MutationObserver(function(){injectSettingsUI()}).observe(document.body,{childList:true,subtree:true});
  setTimeout(injectSettingsUI,500);
})();
ZOOMJS
        info "  ✓ Card hover zoom feature injected"
    fi

    PRECOMPRESS_DIST="$FRONTEND_OUTPUT" npm --prefix "$FRONTEND_DIR" run postbuild
    python3 "$cache_script" record
    info "Frontend build complete"
}

# ── Main flow ─────────────────────────────────────────────────────────────────

main() {
    build_frontend
}

main "$@"
