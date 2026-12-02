/* সাজনী: শুধু ইনস্টল সুবিধার জন্য। কিছু ক্যাশ করে না, তাই সাইট আপডেট করলে পুরোনো পাতা আটকে থাকে না। */
self.addEventListener('install',function(){self.skipWaiting()});
self.addEventListener('activate',function(e){e.waitUntil(self.clients.claim())});
self.addEventListener('fetch',function(){});
