-- সাজনী অ্যাডমিন প্যানেলের জন্য: রিভিউ দেখা, অনুমোদন ও মোছার অনুমতি (শুধু আপনার অ্যাডমিন অ্যাকাউন্টের)
-- Supabase > SQL Editor-এ পুরোটা পেস্ট করে একবার Run করুন (sajoni_accounts_reviews.sql চালানোর পরে)।
drop policy if exists "sajoni admin reviews" on public.reviews;
create policy "sajoni admin reviews" on public.reviews
  for all to authenticated
  using (auth.uid() = '9aa2e054-a19a-4f86-aaf7-25f13e720722')
  with check (auth.uid() = '9aa2e054-a19a-4f86-aaf7-25f13e720722');
