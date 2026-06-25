import { useQuery } from '@tanstack/react-query';
import { contentApi } from '../api/user';
import { PageFrame } from '../components/cyber';

type HelpItem = { id: string; title: string; body: string };

export default function HelpPage() {
  const { data } = useQuery({ queryKey: ['help'], queryFn: () => contentApi.help() });
  const help = data as { faqUrl?: string; conciergeUrl?: string; items?: HelpItem[] } | undefined;

  return (
    <PageFrame title="Help" titleDataText="HELP" subtitle="FAQ and support channels">
      {help?.faqUrl && (
        <p><a className="app-link" href={help.faqUrl} target="_blank" rel="noreferrer">Open FAQ</a></p>
      )}
      {help?.conciergeUrl && (
        <p><a className="app-link" href={help.conciergeUrl}>Contact support</a></p>
      )}
      <div className="app-stack">
        {(help?.items || []).map((item) => (
          <section key={item.id} className="cyber-card cyber-chamfer">
            <h3 className="app-section-title">{item.title}</h3>
            <p>{item.body}</p>
          </section>
        ))}
      </div>
    </PageFrame>
  );
}
