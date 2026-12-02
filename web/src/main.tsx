import React from 'react'
import ReactDOM from 'react-dom/client'
import App from './App'
import AsciiBackground from './components/AsciiBackground'
import './index.css'

ReactDOM.createRoot(document.getElementById('root')!).render(
  <React.StrictMode>
    <App />
    <AsciiBackground />
  </React.StrictMode>,
)
