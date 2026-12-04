import { useCallback, useEffect, useState } from 'react'
import { Link } from 'react-router-dom'
import { fetchJson, shortVersion } from '../api.js'

export default function Home() {
  const [instance, setInstance] = useState(null)
  const [database, setDatabase] = useState(null)
  const [error, setError] = useState(null)
  const [loading, setLoading] = useState(true)

  const load = useCallback(async () => {
    setLoading(true)
    setError(null)
    try {
      const [instanceData, dbData] = await Promise.all([
        fetchJson('/api/instance'),
        fetchJson('/api/db'),
      ])
      setInstance(instanceData)
      setDatabase(dbData)
    } catch (err) {
      setError(err.message)
    } finally {
      setLoading(false)
    }
  }, [])

  useEffect(() => {
    load()
  }, [load])

  const dbConnected = database?.connected === true

  return (
    <>
      <section className="hero">
        <div className="eyebrow">
          <span className="dot" />
          {instance?.environment ?? 'production'} · ap-southeast-2 · private subnet
        </div>
        <h1>Three-tier application on AWS</h1>
        <p className="lede">
          This page is served by an EC2 instance in a private subnet. Requests arrive
          through the Application Load Balancer, and each visit is recorded in PostgreSQL.
          Reload the page to reach a different instance.
        </p>
        <div className="actions">
          <button className="button" onClick={() => window.location.reload()}>
            Reload page
          </button>
          <Link className="button ghost" to="/details">
            Instance details
          </Link>
        </div>
      </section>

      {error && (
        <div className="alert" role="alert">
          Could not reach the API: {error}
          <button className="link-button" onClick={load}>Retry</button>
        </div>
      )}

      <section className="grid">
        <article className="card">
          <header className="card-head">
            <span className="label">This instance</span>
            <span className="badge badge-blue">{instance?.availabilityZone ?? '…'}</span>
          </header>

          <div className="instance-id">{instance?.instanceId ?? 'loading…'}</div>
          <div className="sub">Spring Boot backend · Java runtime</div>

          <dl className="kv">
            <div>
              <dt>Hostname</dt>
              <dd>{instance?.hostname ?? '—'}</dd>
            </div>
            <div>
              <dt>Private IP</dt>
              <dd className="mono">{instance?.privateIp ?? '—'}</dd>
            </div>
            <div>
              <dt>Environment</dt>
              <dd>{instance?.environment ?? '—'}</dd>
            </div>
          </dl>

          <p className="hint">
            Reload the page a few times to see a different instance ID and Availability Zone.
          </p>
        </article>

        <article className="card">
          <header className="card-head">
            <span className="label">Database connection</span>
            <span className={`badge ${dbConnected ? 'badge-green' : 'badge-red'}`}>
              {loading ? 'checking' : dbConnected ? 'connected' : 'unavailable'}
            </span>
          </header>

          <div className={`db-status ${dbConnected ? 'ok' : 'down'}`}>
            <span className={`status-dot ${dbConnected ? 'ok' : 'down'}`} />
            <div>
              <strong>{dbConnected ? 'PostgreSQL is reachable' : 'No database connection'}</strong>
              <small>
                {dbConnected
                  ? shortVersion(database?.version)
                  : database?.error || 'Waiting for the backend…'}
              </small>
            </div>
          </div>

          <dl className="kv compact">
            <div>
              <dt>Engine</dt>
              <dd>{database?.engine ?? 'PostgreSQL'}</dd>
            </div>
            <div>
              <dt>Database</dt>
              <dd className="mono">{database?.database ?? '—'}</dd>
            </div>
            <div>
              <dt>Latency</dt>
              <dd>{database?.latencyMs != null ? `${database.latencyMs} ms` : '—'}</dd>
            </div>
            <div>
              <dt>Total visits</dt>
              <dd>{database?.totalVisits ?? '—'}</dd>
            </div>
            <div>
              <dt>Instances seen</dt>
              <dd>{database?.distinctInstances ?? '—'}</dd>
            </div>
          </dl>

          <p className="hint">
            Every page load inserts a row into <code>app_visits</code> and reads the total back.
          </p>
        </article>
      </section>

      <section className="flow-card">
        <div className="flow-node">
          <span className="flow-label">Edge</span>
          <strong>Internet</strong>
        </div>
        <span className="arrow">→</span>
        <div className="flow-node">
          <span className="flow-label">Public subnets</span>
          <strong>ALB :80</strong>
        </div>
        <span className="arrow">→</span>
        <div className="flow-node accent">
          <span className="flow-label">Private app subnets</span>
          <strong>{instance?.instanceId ?? 'EC2 ASG'}</strong>
        </div>
        <span className="arrow">→</span>
        <div className="flow-node">
          <span className="flow-label">Private db subnets</span>
          <strong>RDS :5432</strong>
        </div>
      </section>
    </>
  )
}
