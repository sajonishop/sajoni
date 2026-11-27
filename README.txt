সাজনী — আসল সাইট

১. Supabase > SQL Editor-এ sajoni_accounts_reviews.sql পুরোটা পেস্ট করে Run করুন (একবারই)।
   এতে কাস্টমার অ্যাকাউন্ট ও রিভিউ চালু হবে। এটি আপনার admin লগইন বা পুরোনো টেবিলে হাত দেয় না।
২. index.html + img ফোল্ডার হোস্টিংয়ে আপলোড করুন (Netlify / Cloudflare Pages / Vercel)।
৩. রিভিউ অনুমোদন: Supabase > Table Editor > reviews > approved = true।
৪. ফোন, bKash/Nagad নম্বর বদলাতে index.html-এর CFG ও PAYS অংশ দেখুন।
৫. ইমেইল লগইন + ইমেইলে কোড পাঠিয়ে পাসওয়ার্ড রিসেট (Gmail দিয়ে):
   ক) SQL Editor-এ sajoni_email_login.sql পুরোটা Run করুন (sajoni_accounts_reviews.sql চালানোর পরে)।
   খ) Google অ্যাকাউন্টে ২-ধাপ যাচাই চালু করে "App password" বানান (myaccount.google.com > Security > App passwords)।
   গ) Supabase > Edge Functions > New function > নাম: sj-reset-request
      edge-function/index.ts-এর কোড পেস্ট করে Deploy করুন। "Verify JWT" অপশনটি বন্ধ (off) রাখুন।
   ঘ) Edge Functions > Secrets-এ দুটি যোগ করুন:
      GMAIL_USER = আপনার gmail ঠিকানা
      GMAIL_APP_PASSWORD = ওই App password (স্পেস ছাড়া)
   ঙ) সাইটে নতুন অ্যাকাউন্ট খুলে (ইমেইলসহ) "পাসওয়ার্ড ভুলে গেছেন?" দিয়ে একবার পরীক্ষা করুন।
   Gmail দিনে প্রায় ৫০০টি মেইল পাঠাতে দেয়। ক্রেতা বেশি হলে পরে Resend/SendGrid-এ নেওয়া যাবে।
   ইমেইল না দিলে ক্রেতার পাসওয়ার্ড রিসেট SQL ফাইলের শেষের কমান্ডে আপনি করে দিতে পারবেন।

৬. অ্যাডমিন প্যানেল (admin ফোল্ডার):
   সাইটের ঠিকানার শেষে /admin/ দিলে খুলবে (যেমন yourdomain.com/admin/)।
   লগইন করবেন আপনার আগের Paboo অ্যাডমিনের ইমেইল-পাসওয়ার্ড দিয়ে (একই Supabase অ্যাকাউন্ট)।
   এটি আগের অ্যাডমিনের মতোই একই ডাটাবেস ব্যবহার করে, কিন্তু শুধু পোশাকের পণ্য, ক্যাটাগরি ও অর্ডার দেখায় (গ্যাজেট বাদ)।
   আগের Paboo অ্যাডমিন ও সাইট একদম অক্ষত থাকে।

৭. রিভিউ অনুমোদন (অ্যাডমিন > Reviews):
   SQL Editor-এ sajoni_admin_policies.sql একবার Run করুন। এরপর অ্যাডমিন প্যানেলে Reviews পেজ থেকে
   ক্রেতার রিভিউ Approve / লুকানো / মোছা যাবে। Approve না করলে রিভিউ সাইটে দেখা যায় না।


[ফ্ল্যাট ভার্সন] সব ফাইল একই জায়গায়। অ্যাডমিন খুলবেন yourdomain.com/admin.html ঠিকানায়। edge-function.ts ফাইলটার ভেতরের কোডই Supabase Edge Function-এ বসাবেন।
