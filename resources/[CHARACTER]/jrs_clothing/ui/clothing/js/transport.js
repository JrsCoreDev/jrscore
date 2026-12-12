/* JRS appearance NUI transport: request delivery, keyed coalescing and cancellation. */
(function(global){
    'use strict';
    function create(options){
        const pending=new Map();
        let generation=0;
        function request(name,payload){
            return fetch('https://'+options.resource+'/'+name,{
                method:'POST',headers:{'Content-Type':'application/json; charset=UTF-8'},body:JSON.stringify(payload||{})
            }).then(response=>response.json()).catch(()=>typeof options.failure==='function'?options.failure():null);
        }
        function latest(key,name,payload,delay){
            const previous=pending.get(key);
            if(previous){previous.name=name;previous.data=payload;return;}
            const epoch=generation,entry={name,data:payload,timer:0};
            entry.timer=setTimeout(()=>{
                pending.delete(key);
                if(epoch!==generation)return;
                request(entry.name,entry.data).then(result=>{
                    if(epoch===generation&&typeof options.onResult==='function')options.onResult(result);
                });
            },delay||options.delay||60);
            pending.set(key,entry);
        }
        function clear(){
            generation++;
            pending.forEach(entry=>clearTimeout(entry.timer));
            pending.clear();
        }
        return Object.freeze({request,latest,clear,pending});
    }
    global.JrsAppearanceTransport=Object.freeze({create});
})(window);
