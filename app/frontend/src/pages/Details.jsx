import { useCallback, useEffect, useState } from 'react'
import { Link } from 'react-router-dom'
import { fetchJson, shortVersion } from '../api.js'

function Row({ label, value, mono }) {
  return (
    <div className="detail-row">
      <span>{label}</span>
      <strong className={mono ? 'mono' : ''}>{value ?? '—'}</strong>
    </div>
  )
}

export default function Details() {
  const [instance, setInstance] = useState(null)
  const [database, setDatabase] = useState(null)
  const [error, setError] = useState(null)

  const load = useCallback(async () => {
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
    }
  }, [])

  useEffect(() => {
    load()
  }, [load])

  return (
    <section className="page">
      <Link to="/" className="back">← Back to overview</Link>

      <header className="page-head">
        <div>
          <span className="label">Instance information</span>
          <h2>Instance and database details</h2>
        </div>
        <button className="button ghost" onClick={load}>Refresh</button>
      </header>

      {error && <div className="alert">{error}</div>}

      <div className="detail-grid">
        <article className="card">
          <header className="card-head">
            <span className="label">Compute instance</span>
            <span className="badge badge-blue">{instance?.availabilityZone ?? '—'}</span>
          </header>

          <Row label="Instance ID" value={instance?.instanceId} mono />
          <Row label="Availability Zone" value={instance?.availabilityZone} />
          <Row label="Hostname" value={instance?.hostname} mono />
          <Row label="Private IP" value={instance?.privateIp} mono />
          <Row label="Environment" value={instance?.environment} />
          <Row label="Runtime" value={instance?.runtime} />
          <Row label="Served at" value={instance?.servedAt} mono />
        </article>

        <article className="card">
          <header className="card-head">
            <span className="label">PostgreSQL</span>
            <span className={`badge ${database?.connected ? 'badge-green' : 'badge-red'}`}>
              {database?.connected ? 'connected' : 'unavailable'}
            </span>
          </header>

          <Row label="Status" value={database?.connected ? 'Connection successful' : 'Connection failed'} />
          <Row label="Engine" value={database?.engine} />
          <Row label="Database" value={database?.database} mono />
          <Row label="Version" value={shortVersion(database?.version)} />
          <Row label="Round-trip" value={database?.latencyMs != null ? `${database.latencyMs} ms` : null} />
          <Row label="Rows in app_visits" value={database?.totalVisits} />
          <Row label="Distinct instances" value={database?.distinctInstances} />
          {!database?.connected && <Row label="Error" value={database?.error} />}
        </article>
      </div>

      <p className="hint">
        The backend calls the EC2 metadata service (IMDSv2) for its identity and talks to
        RDS over the private database subnet on port 5432. Nothing is exposed publicly.
      </p>
    </section>
  )
}
