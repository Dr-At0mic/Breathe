import { useQuery } from '@tanstack/react-query';
import { contentApi } from '../api/user';

type HelpItem = { id: string; title: string; body: string };

export default function HelpPage() {
  const { data } = useQuery({ queryKey: ['help'], queryFn: () => contentApi.help() });
  const help = data as { faqUrl?: string; conciergeUrl?: string; items?: HelpItem[] } | undefined;

  return (
    <div className="stack">
      <h2>Help & support</h2>
      {help?.faqUrl && <p><a href={help.faqUrl} target="_blank" rel="noreferrer">FAQ</a></p>}
      {help?.conciergeUrl && <p><a href={help.conciergeUrl}>Contact support</a></p>}
      {(help?.items || []).map((item) => (
        <section key={item.id} className="card">
          <h3>{item.title}</h3>
          <p>{item.body}</p>
        </section>
      ))}
    </div>
  );
}
