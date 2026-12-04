import { Link, Route, Routes } from 'react-router-dom'
import Home from './pages/Home.jsx'
import Details from './pages/Details.jsx'

export default function App() {
  return (
    <div className="shell">
      <header className="topbar">
        <Link to="/" className="brand">
          <span>
            <strong>Module 7 Assignment</strong>
            <small>React · Spring Boot · PostgreSQL</small>
          </span>
        </Link>
        <nav className="nav">
          <Link to="/">Overview</Link>
          <Link to="/details">Instance details</Link>
        </nav>
      </header>

      <main>
        <Routes>
          <Route path="/" element={<Home />} />
          <Route path="/details" element={<Details />} />
        </Routes>
      </main>

      <footer className="footer">
        <span>React · Spring Boot · PostgreSQL · Terraform</span>
        <span>Traffic: Internet → ALB → private EC2 → private RDS</span>
      </footer>
    </div>
  )
}
