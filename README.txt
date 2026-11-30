সাজনী — সব ফাইল একই জায়গায়
1) Supabase > Authentication > Users > Add user (আপনার অ্যাডমিন ইমেইল ও পাসওয়ার্ড, Auto Confirm চালু)
2) Supabase > SQL Editor-এ sajoni_setup_all.sql পুরোটা Run, তারপর sajoni_update2.sql পুরোটা Run
3) এই ফাইলগুলো GitHub-এ আপলোড -> Cloudflare Pages
4) সাইট: yourdomain/  |  অ্যাডমিন: yourdomain/admin.html
5) ইমেইলে পাসওয়ার্ড রিসেট কোড (ঐচ্ছিক): edge-function.ts Supabase Edge Function হিসেবে বসান
